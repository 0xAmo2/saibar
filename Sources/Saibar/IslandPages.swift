import SwiftUI

/// Turns trackpad and mouse scrolling into page turns: one per swipe.
struct PageSwipe {
    private var travel = CGSize.zero
    private var isDone = false
    private var lastClick = Date.distantPast

    /// Returns 1 for the next page, -1 for the previous one, otherwise 0.
    mutating func turn(by delta: CGSize, phase: NSEvent.Phase, momentum: NSEvent.Phase, at time: Date = Date()) -> Int {
        guard momentum.isEmpty else { return 0 }
        if phase.isEmpty { // a mouse wheel, which has no beginning or end
            guard abs(delta.width) > abs(delta.height), time.timeIntervalSince(lastClick) > 0.35 else { return 0 }
            lastClick = time
            return delta.width < 0 ? 1 : -1
        }
        if phase.contains(.began) || phase.contains(.mayBegin) {
            travel = .zero
            isDone = false
        }
        travel.width += delta.width
        travel.height += delta.height
        guard !isDone, abs(travel.width) > 30, abs(travel.width) > abs(travel.height) * 1.5 else { return 0 }
        isDone = true
        return travel.width < 0 ? 1 : -1
    }
}

/// The pages side by side, showing the current one.
struct PagesView: View {
    let model: IslandModel
    let width: CGFloat

    var body: some View {
        let pages = model.pages
        let current = model.page
        let index = pages.firstIndex { $0.id == current.id } ?? 0
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(pages) { page in
                    let isCurrent = page.id == current.id
                    PageView(model: model, page: page)
                        .padding(.horizontal, 22)
                        .padding(.top, 4)
                        .frame(width: width)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .opacity(isCurrent ? 1 : 0)
                        .allowsHitTesting(isCurrent)
                        .accessibilityHidden(!isCurrent)
                }
            }
            .offset(x: -CGFloat(index) * width)
            .frame(width: width, alignment: .leading)
            .clipped()
            if pages.count > 1 { PageDots(model: model, pages: pages, current: current.id) }
        }
    }
}

private struct PageDots: View {
    let model: IslandModel
    let pages: [IslandModel.ShownPage]
    let current: UUID

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pages) { page in
                let isCurrent = page.id == current
                Button { model.show(page.id) } label: {
                    Circle()
                        .fill(Color.white.opacity(isCurrent ? 0.95 : 0.3))
                        .frame(width: 6, height: 6)
                        .frame(width: 16, height: IslandModel.dotsHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(page.name)
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
    }
}

/// One page: its blocks on the grid, or a hint when it has none.
struct PageView: View {
    let model: IslandModel
    let page: IslandModel.ShownPage

    var body: some View {
        if page.blocks.isEmpty {
            Text("Nothing to show. Add blocks in Settings → Island.")
                .font(.system(size: 12)).foregroundStyle(PlannerStyle.faint)
                .frame(maxWidth: .infinity).frame(height: IslandModel.rowHeight)
        } else {
            BlockGrid(blocks: page.blocks, placements: page.placements) { block in
                BlockView(model: model, block: block)
            }
        }
    }
}

/// Lays blocks out on the page grid: four columns, rows of `rowHeight`.
struct BlockGrid<Content: View>: View {
    let blocks: [Block]
    let placements: [Placement]
    var width: CGFloat = IslandModel.pageWidth
    @ViewBuilder let content: (Block) -> Content

    var body: some View {
        let rows = placements.map { $0.row + $0.size.rows }.max() ?? 0
        ZStack(alignment: .topLeading) {
            ForEach(Array(zip(blocks, placements)), id: \.0.id) { block, place in
                let frame = Self.frame(of: place, width: width)
                content(block)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: width, height: IslandModel.gridHeight(rows: rows), alignment: .topLeading)
    }

    /// Where a placement sits in a grid this wide.
    static func frame(of place: Placement, width: CGFloat) -> CGRect {
        let column = (width - IslandModel.gap * 3) / 4
        let x = CGFloat(place.column) * (column + IslandModel.gap)
        let y = CGFloat(place.row) * (IslandModel.rowHeight + IslandModel.gap)
        let w = CGFloat(place.size.columns) * column + CGFloat(place.size.columns - 1) * IslandModel.gap
        return CGRect(x: x, y: y, width: w, height: IslandModel.gridHeight(rows: place.size.rows))
    }
}
