import SwiftUI
import UniformTypeIdentifiers

/// Settings → Island: build each page of the island from blocks.
struct IslandEditor: View {
    @Bindable var settings: AppSettings
    let model: IslandModel
    @State private var pageID: UUID?
    @State private var blockID: UUID?
    @State private var search = ""
    @State private var undo: (text: String, layout: IslandLayout)?
    @State private var problem: String?
    @State private var choosingTemplate = false
    @State private var targetTab: UUID?
    @State private var targetsCanvas = false

    private var pages: [LayoutPage] { settings.layout.pages }
    private var pageIndex: Int? { pages.firstIndex { $0.id == pageID } ?? (pages.isEmpty ? nil : 0) }
    private var page: LayoutPage? { pageIndex.map { pages[$0] } }
    private var block: Block? { page?.blocks.first { $0.id == blockID } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(title: "Island", subtitle: "Every page is yours to fill.")
            tabs
            HStack(alignment: .top, spacing: 12) {
                library.frame(width: 222)
                canvas.frame(width: 432)
                inspector.frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Changes

    /// Applies an edit; with `undoText`, offers to take it back.
    private func change(_ undoText: String? = nil, _ edit: (inout IslandLayout) -> Void) {
        let before = settings.layout
        var layout = before
        edit(&layout)
        guard layout != before else { return }
        withAnimation(.snappy(duration: 0.25)) { settings.layout = layout }
        problem = nil
        if let undoText { undo = (undoText, before) }
    }

    private func add(_ kind: BlockKind, at index: Int? = nil, to target: UUID? = nil) {
        guard let p = pages.firstIndex(where: { $0.id == (target ?? page?.id) }) else { return }
        let blocks = pages[p].blocks
        guard let size = IslandLayout.sizeToAdd(kind, to: blocks, at: index) else {
            problem = "No room for \(kind.name) on \(pages[p].name)"
            return
        }
        let block = Block(kind, size)
        change { $0.pages[p].blocks.insert(block, at: min(index ?? blocks.count, blocks.count)) }
        if pages[p].id == page?.id { blockID = block.id }
    }

    /// Moves a block to `index` of a page, smaller if that's what fits there.
    private func move(_ id: UUID, to target: UUID, at index: Int?) -> Bool {
        var layout = settings.layout
        guard let from = layout.pages.firstIndex(where: { $0.blocks.contains { $0.id == id } }),
              let to = layout.pages.firstIndex(where: { $0.id == target }),
              let at = layout.pages[from].blocks.firstIndex(where: { $0.id == id }) else { return false }
        var block = layout.pages[from].blocks.remove(at: at)
        let rest = layout.pages[to].blocks
        let spot = min(index ?? rest.count, rest.count)
        let sizes = [block.size] + block.kind.sizes.reversed().filter { $0 != block.size }
        guard let size = sizes.first(where: { size in
            var list = rest
            block.size = size
            list.insert(block, at: spot)
            return IslandLayout.fits(list)
        }) else {
            problem = "No room for \(block.kind.name) on \(layout.pages[to].name)"
            return false
        }
        block.size = size
        layout.pages[to].blocks.insert(block, at: spot)
        change(from == to ? nil : "Moved to \(layout.pages[to].name)") { $0 = layout }
        if from != to { blockID = nil }
        return true
    }

    private func drop(_ items: [String], on target: UUID, at point: CGPoint?) -> Bool {
        guard let item = items.first, let p = pages.firstIndex(where: { $0.id == target }) else { return false }
        if item.hasPrefix("new:"), let kind = BlockKind(rawValue: String(item.dropFirst(4))) {
            let index = point.map { insertionIndex($0, in: pages[p].blocks) }
            let count = pages[p].blocks.count
            add(kind, at: index, to: target)
            return pages[p].blocks.count > count
        }
        if item.hasPrefix("move:"), let id = UUID(uuidString: String(item.dropFirst(5))) {
            let others = pages[p].blocks.filter { $0.id != id }
            return move(id, to: target, at: point.map { insertionIndex($0, in: others) })
        }
        return false
    }

    /// Where a block dropped at this point goes: before the blocks after it.
    private func insertionIndex(_ point: CGPoint, in blocks: [Block]) -> Int {
        let column = Int(point.x / ((IslandModel.pageWidth + IslandModel.gap) / 4))
        let row = Int(point.y / (IslandModel.rowHeight + IslandModel.gap))
        let spot = min(3, max(0, row)) * 4 + min(3, max(0, column))
        let placements = IslandLayout.pack(blocks) ?? []
        return placements.filter { $0.row * 4 + $0.column < spot }.count
    }

    // MARK: Tabs

    private var tabs: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(pages) { page in tab(page) }
                Button { choosingTemplate = true } label: {
                    Text("+ Page").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.lagoon)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .overlay(Capsule().stroke(Theme.lagoon.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $choosingTemplate, arrowEdge: .bottom) { templates }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.never)
    }

    private func tab(_ page: LayoutPage) -> some View {
        let selected = page.id == self.page?.id
        let targeted = targetTab == page.id
        return Button {
            pageID = page.id
            blockID = nil
        } label: {
            HStack(spacing: 5) {
                if !page.isShown { Image(systemName: "eye.slash").font(.system(size: 10)) }
                Text(page.name).lineLimit(1)
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(selected ? Color(red: 0.02, green: 0.19, blue: 0.2) : page.isShown ? Theme.ink : Theme.soft)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(selected ? AnyShapeStyle(Theme.lagoon) : AnyShapeStyle(Theme.panel), in: Capsule())
            .overlay(Capsule().stroke(targeted ? Theme.gold : selected ? .clear : Theme.line, lineWidth: targeted ? 2 : 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .dropDestination(for: String.self) { items, _ in
            drop(items, on: page.id, at: nil)
        } isTargeted: { targetTab = $0 ? page.id : (targetTab == page.id ? nil : targetTab) }
    }

    private var templates: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("New page").font(Theme.title(15))
            ForEach(IslandLayout.templates, id: \.name) { template in
                Button {
                    let new = LayoutPage(name: template.name == "Blank page" ? "Page \(pages.count + 1)" : template.name,
                                         blocks: template.blocks.map { Block($0.0, $0.1) })
                    change { $0.pages.append(new) }
                    pageID = new.id
                    blockID = nil
                    choosingTemplate = false
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(template.name).font(.system(size: 13, weight: .semibold))
                        Text(template.detail).font(.system(size: 11)).foregroundStyle(Theme.soft)
                    }
                    .frame(width: 200, alignment: .leading)
                    .padding(8)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(Theme.window)
        .foregroundStyle(Theme.ink)
    }

    // MARK: Library

    private var library: some View {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let kinds = BlockKind.allCases.filter { query.isEmpty || $0.name.lowercased().contains(query) || $0.detail.lowercased().contains(query) }
        let groups = ["Agents", "Everyday", "Planner", "Time"].filter { group in kinds.contains { $0.group == group } }
        let blocks = page?.blocks ?? []
        let full = BlockKind.allCases.allSatisfy { IslandLayout.sizeToAdd($0, to: blocks) == nil }
        return EditorPanel {
            Text("Blocks").font(Theme.title(16))
            TextField("Search blocks", text: $search)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Theme.well, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
            if full && page != nil {
                Text("This page is full. Remove or shrink a block, or drop a block on another page’s tab.")
                    .font(.system(size: 11.5)).foregroundStyle(Theme.gold)
                    .padding(9)
                    .background(Theme.gold.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.gold.opacity(0.3)))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(groups, id: \.self) { group in
                        Text(group.uppercased()).font(.system(size: 10, weight: .semibold)).kerning(0.8)
                            .foregroundStyle(Theme.soft.opacity(0.8)).padding(.top, 4)
                        ForEach(kinds.filter { $0.group == group }) { kind in
                            libraryRow(kind, fits: IslandLayout.sizeToAdd(kind, to: blocks) != nil)
                        }
                    }
                    if kinds.isEmpty {
                        Text("No block called that.").font(.system(size: 12)).foregroundStyle(Theme.soft)
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .frame(height: 520)
    }

    private func libraryRow(_ kind: BlockKind, fits: Bool) -> some View {
        HStack(spacing: 8) {
            ArtIcon(name: kind.icon, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.name).font(.system(size: 12.5, weight: .semibold))
                Text(kind.detail).font(.system(size: 10.5)).foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            Button { add(kind) } label: {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Theme.well, in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!fits || page == nil)
            .accessibilityLabel("Add \(kind.name)")
        }
        .padding(8)
        .background(Theme.panel2.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
        .opacity(fits ? 1 : 0.5)
        .contentShape(Rectangle())
        .draggable("new:\(kind.rawValue)") { DragChip(icon: kind.icon, name: kind.name) }
        .help(fits ? "Drag onto the island, or press +" : "No room on this page")
    }

    // MARK: Canvas

    private var canvas: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let page {
                    (Text("Editing ") + Text(page.name).bold().foregroundColor(Theme.ink) + Text(", real size"))
                }
                Spacer()
                Text(problem ?? room).foregroundStyle(problem == nil ? Theme.soft : Theme.gold)
            }
            .font(.system(size: 12)).foregroundStyle(Theme.soft).lineLimit(1)

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.33, blue: 0.37), Color(red: 0.08, green: 0.17, blue: 0.21)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
                island
            }
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: 14))

            if let undo {
                HStack {
                    Text(undo.text).font(.system(size: 12.5))
                    Spacer()
                    Button("Undo") {
                        withAnimation(.snappy(duration: 0.25)) { settings.layout = undo.layout }
                        self.undo = nil
                    }
                    .buttonStyle(GameButton(kind: .lagoon))
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
                .transition(.opacity)
                .task(id: undo.text + "\(undo.layout.pages.count)") {
                    try? await Task.sleep(for: .seconds(8))
                    withAnimation { self.undo = nil }
                }
            }
            Text("Drag blocks to move them, or onto a tab to send them to that page. Click one to resize it or set it up.")
                .font(.system(size: 11.5)).foregroundStyle(Theme.soft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var room: String {
        let used = (page?.blocks ?? []).map(\.size.cells).reduce(0, +)
        let free = IslandLayout.columns * IslandLayout.rows - used
        return free <= 0 ? "Page is full" : "\(free) of 16 spaces free"
    }

    private var island: some View {
        let shown = pages.filter(\.isShown)
        return VStack(spacing: 0) {
            HStack {
                Text(Date(), format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                Spacer()
                if let level = model.battery.level { Text("\(level)%") }
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .padding(.horizontal, 22)
            .frame(height: 32)
            grid
                .padding(.horizontal, 22)
                .padding(.top, 4)
            HStack(spacing: 10) {
                ForEach(shown) { item in
                    Circle().fill(Color.white.opacity(item.id == page?.id ? 0.95 : 0.3)).frame(width: 6, height: 6)
                }
            }
            .frame(height: 18)
        }
        .padding(.bottom, 6)
        .frame(width: IslandModel.expandedWidth)
        .background(Color.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var grid: some View {
        let blocks = page?.blocks ?? []
        let placements = IslandLayout.pack(blocks) ?? []
        let width = IslandModel.pageWidth
        let cell = (width - IslandModel.gap * 3) / 4
        return ZStack(alignment: .topLeading) {
            // The empty spaces, so it's clear where a block can go.
            ForEach(0..<16, id: \.self) { index in
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.white.opacity(targetsCanvas ? 0.2 : 0.08), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(width: cell, height: IslandModel.rowHeight)
                    .offset(x: CGFloat(index % 4) * (cell + IslandModel.gap), y: CGFloat(index / 4) * (IslandModel.rowHeight + IslandModel.gap))
            }
            if blocks.isEmpty {
                Text("Drag blocks here from the library")
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.45))
                    .frame(width: width, height: IslandModel.gridHeight(rows: 4))
            }
            BlockGrid(blocks: blocks, placements: placements) { block in
                EditorBlock(model: model, block: block, isOn: model.isAvailable(block.kind), isSelected: block.id == blockID) {
                    remove(block)
                }
                .onTapGesture { blockID = block.id == blockID ? nil : block.id }
                .draggable("move:\(block.id.uuidString)") { DragChip(icon: block.kind.icon, name: block.kind.name) }
            }
        }
        .frame(width: width, height: IslandModel.gridHeight(rows: 4), alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { blockID = nil }
        .dropDestination(for: String.self) { items, point in
            guard let page else { return false }
            return drop(items, on: page.id, at: point)
        } isTargeted: { targetsCanvas = $0 }
    }

    private func remove(_ block: Block) {
        guard let p = pageIndex else { return }
        change("\(block.kind.name) removed") { $0.pages[p].blocks.removeAll { $0.id == block.id } }
        blockID = nil
    }

    // MARK: Inspector

    @ViewBuilder private var inspector: some View {
        if let block, let p = pageIndex {
            BlockInspector(block: block, siblings: pages[p].blocks, isOn: model.isAvailable(block.kind),
                           update: { edit in
                               change { layout in
                                   if let b = layout.pages[p].blocks.firstIndex(where: { $0.id == block.id }) { edit(&layout.pages[p].blocks[b]) }
                               }
                           },
                           shift: { step in
                               change { layout in
                                   var list = layout.pages[p].blocks
                                   guard let b = list.firstIndex(where: { $0.id == block.id }), list.indices.contains(b + step) else { return }
                                   list.swapAt(b, b + step)
                                   if IslandLayout.fits(list) { layout.pages[p].blocks = list }
                               }
                           },
                           remove: { remove(block) },
                           back: { blockID = nil })
        } else if let page, let p = pageIndex {
            pagePanel(page, index: p)
        } else {
            EditorPanel {
                Text("No pages").font(Theme.title(16))
                Button("+ Page") { choosingTemplate = true }.buttonStyle(GameButton(kind: .lagoon))
            }
        }
    }

    private func pagePanel(_ page: LayoutPage, index p: Int) -> some View {
        EditorPanel {
            HStack(spacing: 10) {
                ArtIcon(name: "island", size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Page").font(Theme.title(16))
                    Text("\(page.blocks.count) block\(page.blocks.count == 1 ? "" : "s")").font(.system(size: 11.5)).foregroundStyle(Theme.soft)
                }
            }
            label("Name")
            TextField("Page name", text: Binding(get: { page.name }, set: { name in change { $0.pages[p].name = name } }))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Theme.well, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
            HStack {
                Text("Show this page").font(.system(size: 12.5, weight: .medium))
                Spacer()
                Switch(isOn: Binding(get: { page.isShown }, set: { shown in change { $0.pages[p].isShown = shown } }))
            }
            HStack(spacing: 6) {
                Button { change { $0.pages.swapAt(p, p - 1) } } label: { Label("Earlier", systemImage: "chevron.left") }
                    .disabled(p == 0)
                Button { change { $0.pages.swapAt(p, p + 1) } } label: { Label("Later", systemImage: "chevron.right") }
                    .disabled(p == pages.count - 1)
            }
            .buttonStyle(GameButton(kind: .plain))
            HStack(spacing: 6) {
                Button("Duplicate") {
                    var copy = page
                    copy.id = UUID()
                    copy.name = page.name + " copy"
                    copy.blocks = page.blocks.map { var block = $0; block.id = UUID(); return block }
                    change { $0.pages.insert(copy, at: p + 1) }
                    pageID = copy.id
                }
                .buttonStyle(GameButton(kind: .plain))
                Button("Delete") {
                    change("“\(page.name)” deleted") { $0.pages.remove(at: p) }
                    pageID = pages[max(0, p - 1)].id
                }
                .buttonStyle(GameButton(kind: .danger))
                .disabled(pages.count == 1)
            }
            Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 2)
            label("The island opens on")
            Segments(selection: Binding(get: { settings.layout.opensOnFirst }, set: { first in change { $0.opensOnFirst = first } }),
                     options: [("Last page", false), ("First page", true)])
            Button("Back to the usual layout") {
                change("Usual layout back") { $0 = .usual }
                pageID = pages.first?.id
                blockID = nil
            }
            .buttonStyle(GameButton(kind: .quiet))
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(settings.layout.pages.map(\.name) == IslandLayout.usual.pages.map(\.name)
                      && settings.layout.pages.map { $0.blocks.map(\.kind) } == IslandLayout.usual.pages.map { $0.blocks.map(\.kind) }
                      && settings.layout.pages.map { $0.blocks.map(\.size) } == IslandLayout.usual.pages.map { $0.blocks.map(\.size) })
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(Theme.soft)
    }
}

/// A panel of the editor.
private struct EditorPanel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line))
    }
}

/// What follows the pointer while dragging a block.
private struct DragChip: View {
    let icon: String
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            ArtIcon(name: icon, size: 22)
            Text(name).font(.system(size: 12.5, weight: .semibold))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Theme.panel2, in: Capsule())
        .foregroundStyle(Theme.ink)
    }
}

/// A block on the editor's island: its real look, not clickable.
private struct EditorBlock: View {
    let model: IslandModel
    let block: Block
    let isOn: Bool
    let isSelected: Bool
    let remove: () -> Void

    var body: some View {
        BlockView(model: model, block: block)
            .allowsHitTesting(false)
            .opacity(isOn ? 1 : 0.35)
            .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? Theme.lagoon : Color.white.opacity(0.08), lineWidth: isSelected ? 2 : 1))
            .overlay(alignment: .bottomLeading) {
                if !isOn {
                    Text("Turned off").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Theme.gold)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.black.opacity(0.7), in: Capsule())
                        .padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Button(action: remove) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Theme.red, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6, y: -6)
                    .accessibilityLabel("Remove \(block.kind.name)")
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(block.kind.name)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The selected block's size and choices.
private struct BlockInspector: View {
    let block: Block
    let siblings: [Block]
    let isOn: Bool
    let update: ((inout Block) -> Void) -> Void
    let shift: (Int) -> Void
    let remove: () -> Void
    let back: () -> Void

    var body: some View {
        let kind = block.kind
        let index = siblings.firstIndex { $0.id == block.id } ?? 0
        EditorPanel {
            Button(action: back) { Label("Page", systemImage: "chevron.left").font(.system(size: 12)) }
                .buttonStyle(.plain).foregroundStyle(Theme.lagoon)
            HStack(spacing: 10) {
                ArtIcon(name: kind.icon, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(kind.name).font(Theme.title(15)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(kind.detail).font(.system(size: 11)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !isOn {
                Text("Its feature is turned off in Settings, so the island skips it until you turn it on.")
                    .font(.system(size: 11)).foregroundStyle(Theme.gold).fixedSize(horizontal: false, vertical: true)
            }
            Text("Size").font(.system(size: 11.5)).foregroundStyle(Theme.soft)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(kind.sizes) { size in sizeButton(size) }
            }
            ForEach(kind.options, id: \.key) { option in
                if let choices = option.choices {
                    Text(option.title).font(.system(size: 11.5)).foregroundStyle(Theme.soft)
                    Picker(option.title, selection: Binding(get: { block.value(option.key) }, set: { value in update { $0.set(option.key, value) } })) {
                        ForEach(choices, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                } else {
                    HStack {
                        Text(option.title).font(.system(size: 12.5, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        Switch(isOn: Binding(get: { block.isOn(option.key) }, set: { on in update { $0.set(option.key, on ? "on" : "off") } }))
                    }
                }
            }
            HStack(spacing: 6) {
                Button { shift(-1) } label: { Label("Earlier", systemImage: "chevron.left") }.disabled(index == 0)
                Button { shift(1) } label: { Label("Later", systemImage: "chevron.right") }.disabled(index == siblings.count - 1)
            }
            .buttonStyle(GameButton(kind: .plain))
            Button("Remove block", action: remove).buttonStyle(GameButton(kind: .danger))
        }
    }

    private func sizeButton(_ size: BlockSize) -> some View {
        let selected = size == block.size
        var list = siblings
        if let i = list.firstIndex(where: { $0.id == block.id }) { list[i].size = size }
        let fits = IslandLayout.fits(list)
        return Button { update { $0.size = size } } label: {
            HStack(spacing: 6) {
                SizeGlyph(size: size)
                Text(size.name).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 7).padding(.vertical, 6)
            .foregroundStyle(selected ? Color(red: 0.02, green: 0.19, blue: 0.2) : Theme.ink)
            .background(selected ? AnyShapeStyle(Theme.lagoon) : AnyShapeStyle(Theme.well), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? .clear : Theme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!fits && !selected)
        .opacity(fits || selected ? 1 : 0.4)
        .help(fits ? size.name : "Doesn’t fit with the other blocks")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A tiny drawing of a size on the 4 by 4 grid.
private struct SizeGlyph: View {
    let size: BlockSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 2).stroke(lineWidth: 1).opacity(0.4)
            RoundedRectangle(cornerRadius: 1.5)
                .frame(width: 14 * CGFloat(size.columns) / 4, height: 14 * CGFloat(size.rows) / 4)
        }
        .frame(width: 14, height: 14)
    }
}
