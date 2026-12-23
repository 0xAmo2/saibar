import AppKit
import SwiftUI

/// Colours shared by the Tasks, Meetings and Notes pages.
enum PlannerStyle {
    static let teal = Color(red: 0.45, green: 0.86, blue: 0.82)
    static let orange = Color.orange
    static let field = Color.white.opacity(0.07)
    static let line = Color.white.opacity(0.1)
    static let soft = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.35)

    static func color(_ rgb: [Double]) -> Color {
        rgb.count == 3 ? Color(red: rgb[0], green: rgb[1], blue: rgb[2]) : teal
    }
}

/// Page name on the left, a detail on the right.
struct PageTitle: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 15, weight: .semibold))
            Spacer()
            Text(detail).font(.system(size: 11)).foregroundStyle(PlannerStyle.soft)
        }
    }
}

/// A small icon button that shows on a row.
private struct RowButton: View {
    let symbol: String
    let label: String
    var tint: Color = PlannerStyle.soft
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Fades the bottom of a list that scrolls.
private struct FadeBottom: ViewModifier {
    func body(content: Content) -> some View {
        content.mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                    startPoint: .top, endPoint: .bottom))
    }
}

/// Marks the island as being typed in, so it stays open, and closes it on Escape.
private struct TypingField: ViewModifier {
    let model: IslandModel
    var focused: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        content
            .onChange(of: focused.wrappedValue) { _, isFocused in model.isTyping = isFocused }
            .onExitCommand { model.close() }
    }
}

// MARK: - Tasks

struct TasksPage: View {
    @Bindable var model: IslandModel
    var showsTitle = true
    var showsField = true
    var showsList = true
    var showsDone = true
    @FocusState private var focused: Bool

    var body: some View {
        let list = model.tasks
        let shown = list.sorted.filter { showsDone || !$0.isDone }
        VStack(alignment: .leading, spacing: 8) {
            if showsTitle {
                PageTitle(title: "Tasks", detail: list.open.isEmpty ? (list.items.isEmpty ? "Nothing to do" : "All done") : "\(list.open.count) left")
            }
            if showsField { field }
            if !showsList {
                EmptyView()
            } else if shown.isEmpty {
                Text(list.items.isEmpty ? "Type a task and press Return.\nFinished tasks clear at midnight." : "All done.")
                    .font(.system(size: 12)).foregroundStyle(PlannerStyle.faint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { task in TaskRow(model: model, task: task) }
                    }
                }
                .scrollIndicators(.never)
                .modifier(FadeBottom())
            }
        }
        .padding(.top, showsTitle ? 2 : 0)
    }

    private var field: some View {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(PlannerStyle.teal)
                TextField("Add a task", text: $model.taskDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($focused)
                    .onSubmit {
                        model.tasks.add(model.taskDraft)
                        model.taskDraft = ""
                    }
                    .modifier(TypingField(model: model, focused: $focused))
                Text("↩").font(.system(size: 10)).foregroundStyle(PlannerStyle.faint)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(PlannerStyle.line))
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(PlannerStyle.field, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? PlannerStyle.teal.opacity(0.7) : PlannerStyle.line))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }
}

struct TaskRow: View {
    let model: IslandModel
    let task: TaskItem

    var body: some View {
        HStack(spacing: 10) {
            Button { withAnimation(.snappy) { model.tasks.toggle(task.id) } } label: {
                ZStack {
                    Circle().stroke(task.isDone ? PlannerStyle.teal : Color.white.opacity(0.4), lineWidth: 1.5)
                    if task.isDone {
                        Circle().fill(PlannerStyle.teal)
                        Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(.black)
                    }
                }
                .frame(width: 16, height: 16)
                .frame(width: 22, height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isDone ? "Mark not done" : "Mark done")

            Text(task.title)
                .font(.system(size: 13))
                .strikethrough(task.isDone)
                .foregroundStyle(task.isDone ? PlannerStyle.faint : .white)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !task.isDone {
                let day = DayLabel.of(task.created)
                Text(day)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(day == "Today" ? PlannerStyle.orange : PlannerStyle.soft)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(day == "Today" ? Color.orange.opacity(0.18) : Color.white.opacity(0.08), in: Capsule())
                RowButton(symbol: "timer", label: "Start a 25-minute focus timer", tint: PlannerStyle.orange) {
                    model.timer.start(minutes: 25)
                }
            }
            RowButton(symbol: "xmark", label: "Delete") { withAnimation(.snappy) { model.tasks.remove(task.id) } }
        }
        .frame(height: 30)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1) }
    }
}

// MARK: - Meetings

struct MeetingsPage: View {
    let model: IslandModel
    var showsTitle = true
    var showsJoin = true
    var showsLater = true

    var body: some View {
        let monitor = model.meetings
        VStack(alignment: .leading, spacing: 8) {
            if showsTitle { PageTitle(title: "Meetings", detail: "From Calendar") }
            switch monitor.access {
            case .granted:
                if let next = monitor.next(after: model.minute) {
                    NextMeeting(model: model, meeting: next, showsJoin: showsJoin)
                    if showsLater { later(after: next) }
                } else {
                    message("No meetings today or tomorrow.")
                }
            case .notAsked, .denied:
                VStack(spacing: 10) {
                    Text(monitor.access == .denied
                         ? "Saibar can’t see your calendar. Turn it on in System Settings, under Calendars."
                         : "See your next meetings here, with a button to join video calls. They’re read from the Calendar app and never leave your Mac.")
                        .font(.system(size: 12)).foregroundStyle(PlannerStyle.soft).multilineTextAlignment(.center)
                    Button(monitor.access == .denied ? "Open System Settings" : "Allow calendar access") { monitor.requestAccess() }
                        .buttonStyle(PillButton())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, showsTitle ? 2 : 0)
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(PlannerStyle.faint).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func later(after next: Meeting) -> some View {
        let rest = model.meetings.upcoming.filter { $0.end > model.minute && $0.id != next.id }
        if !rest.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rest.indices, id: \.self) { index in
                        let meeting = rest[index]
                        let day = DayLabel.of(meeting.start, now: model.minute)
                        if index == 0 || day != DayLabel.of(rest[index - 1].start, now: model.minute) {
                            Text(day.uppercased())
                                .font(.system(size: 9.5, weight: .medium)).kerning(0.6)
                                .foregroundStyle(PlannerStyle.faint)
                                .padding(.top, index == 0 ? 0 : 4).padding(.bottom, 2)
                        }
                        MeetingRow(meeting: meeting)
                    }
                }
            }
            .scrollIndicators(.never)
            .modifier(FadeBottom())
        } else {
            Spacer(minLength: 0)
        }
    }
}

struct NextMeeting: View {
    let model: IslandModel
    let meeting: Meeting
    var showsJoin = true

    var body: some View {
        let now = model.minute
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(PlannerStyle.color(meeting.color)).frame(width: 4)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(when(now)) · \(meeting.start.formatted(date: .omitted, time: .shortened)) – \(meeting.end.formatted(date: .omitted, time: .shortened))".uppercased())
                    .font(.system(size: 10, weight: .semibold)).kerning(0.3)
                    .foregroundStyle(PlannerStyle.teal)
                Text(meeting.title).font(.system(size: 15, weight: .semibold))
                Text([meeting.service, meeting.location, meeting.calendar].compactMap { $0 }.prefix(2).joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(PlannerStyle.soft)
            }
            .lineLimit(1)
            Spacer(minLength: 6)
            if showsJoin, let link = meeting.link {
                Button("Join") {
                    NSWorkspace.shared.open(link)
                    model.close()
                }
                .buttonStyle(PillButton())
                .accessibilityLabel("Join on \(meeting.service ?? "the call")")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(LinearGradient(colors: [Color(red: 0.07, green: 0.23, blue: 0.22), Color(red: 0.05, green: 0.14, blue: 0.13)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(red: 0.11, green: 0.29, blue: 0.27)))
    }

    private func when(_ now: Date) -> String {
        if meeting.isOn(at: now) { return "Now" }
        let minutes = Int((meeting.startsIn(from: now) / 60).rounded(.up))
        if minutes < 60 { return "In \(minutes) min" }
        if Calendar.current.isDate(meeting.start, inSameDayAs: now) {
            return "In \(minutes / 60)h" + (minutes % 60 == 0 ? "" : " \(minutes % 60)m")
        }
        return DayLabel.of(meeting.start, now: now)
    }
}

struct MeetingRow: View {
    let meeting: Meeting

    var body: some View {
        HStack(spacing: 10) {
            Text(meeting.start, format: .dateTime.hour().minute())
                .font(.system(size: 12).monospacedDigit()).foregroundStyle(PlannerStyle.soft)
                .frame(width: 58, alignment: .leading)
            RoundedRectangle(cornerRadius: 1.5).fill(PlannerStyle.color(meeting.color)).frame(width: 3, height: 14)
            Text(meeting.title).font(.system(size: 12.5)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if let tag = meeting.service ?? meeting.location {
                HStack(spacing: 4) {
                    if meeting.service != nil { Circle().fill(PlannerStyle.teal).frame(width: 5, height: 5) }
                    Text(tag).lineLimit(1)
                }
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.75))
                .padding(.horizontal, 6).padding(.vertical, 1.5)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(PlannerStyle.line))
                .frame(maxWidth: 110, alignment: .trailing)
            }
        }
        .frame(height: 23)
    }
}

/// The teal pill used for Join and other main actions.
struct PillButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(PlannerStyle.teal.opacity(configuration.isPressed ? 0.7 : 1), in: Capsule())
            .contentShape(Capsule())
    }
}

// MARK: - Notes

struct NotesPage: View {
    @Bindable var model: IslandModel
    var showsTitle = true
    var showsField = true
    var showsList = true
    @FocusState private var focused: Bool
    /// The note just deleted, for a few seconds, so it can come back.
    @State private var deleted: Note?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsTitle {
                PageTitle(title: "Notes", detail: model.settings.noteShortcut ? "⌃⌥N from anywhere" : "\(model.notes.notes.count) saved")
            }
            if showsField { field }
            if showsList { list }
        }
        .padding(.top, showsTitle ? 2 : 0)
        .onChange(of: model.noteFocus) {
            guard showsField else { return }
            // Wait for the island to open before taking the cursor.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                focused = true
            }
        }
    }

    private var field: some View {
            TextField("Write an idea…  ↩ to save, ⇧↩ for a new line", text: $model.noteDraft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(1...3)
                .focused($focused)
                .onKeyPress(.return, phases: .down) { press in
                    if press.modifiers.contains(.shift) || press.modifiers.contains(.option) {
                        model.noteDraft += "\n"
                    } else if model.saveNote(model.noteDraft) {
                        model.noteDraft = ""
                    }
                    return .handled
                }
                .modifier(TypingField(model: model, focused: $focused))
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(minHeight: 34)
                .background(PlannerStyle.field, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? PlannerStyle.teal.opacity(0.7) : PlannerStyle.line))
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
    }

    @ViewBuilder private var list: some View {
            if let deleted {
                UndoBar(text: "Note deleted") {
                    withAnimation(.snappy) { model.notes.restore(deleted) }
                    self.deleted = nil
                }
                .transition(.opacity)
                .task(id: deleted.id) {
                    try? await Task.sleep(for: .seconds(5))
                    withAnimation(.snappy) { self.deleted = nil }
                }
            }

            if model.notes.notes.isEmpty {
                Text("Ideas you write here stay on this Mac.")
                    .font(.system(size: 12)).foregroundStyle(PlannerStyle.faint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(model.notes.notes) { note in
                            NoteRow(model: model, note: note) {
                                withAnimation(.snappy) {
                                    model.notes.remove(note.id)
                                    deleted = note
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
                .modifier(FadeBottom())
            }
    }
}

private struct NoteRow: View {
    let model: IslandModel
    let note: Note
    let delete: () -> Void
    @State private var hovering = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(note.text).font(.system(size: 12.5)).lineLimit(4).fixedSize(horizontal: false, vertical: true)
            Text(DayLabel.moment(note.created, now: model.minute)).font(.system(size: 10)).foregroundStyle(PlannerStyle.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        // The buttons float over the note, so they never squeeze its text.
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 0) {
                RowButton(symbol: copied ? "checkmark" : "doc.on.doc", label: "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(note.text, forType: .string)
                    copied = true
                }
                if model.settings.showTasks {
                    RowButton(symbol: "checklist", label: "Make it a task") {
                        model.tasks.add(note.text)
                        model.show(.tasks)
                    }
                }
                Divider().frame(height: 14).overlay(Color.white.opacity(0.12)).padding(.horizontal, 2)
                RowButton(symbol: "trash", label: "Delete", tint: Color(red: 1, green: 0.45, blue: 0.42), action: delete)
            }
            .padding(.horizontal, 2)
            .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 8))
            .padding(4)
            .opacity(hovering ? 1 : 0)
        }
        .onHover { hovering = $0; if !$0 { copied = false } }
    }
}

/// "Note deleted · Undo", shown for a few seconds after a delete.
private struct UndoBar: View {
    let text: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(PlannerStyle.faint)
            Text(text).font(.system(size: 12)).foregroundStyle(PlannerStyle.soft)
            Spacer()
            Button(action: undo) {
                Text("Undo").font(.system(size: 12, weight: .semibold)).foregroundStyle(PlannerStyle.teal)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(PlannerStyle.teal.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10).frame(height: 30)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - First page

/// One line on the first page: the next meeting today, and what's left to do.
struct AgendaRow: View {
    let model: IslandModel

    var body: some View {
        if let agenda = model.agenda {
            HStack(spacing: 8) {
                if let meeting = agenda.meeting {
                    Circle().fill(PlannerStyle.color(meeting.color)).frame(width: 8, height: 8).frame(width: 40)
                    Text(meeting.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    Text(when(meeting)).font(.system(size: 12)).foregroundStyle(PlannerStyle.soft).lineLimit(1).layoutPriority(1)
                    Spacer(minLength: 8)
                    if agenda.open > 0 {
                        Button { model.show(.tasks) } label: {
                            Text("\(agenda.open) task\(agenda.open == 1 ? "" : "s")").font(.system(size: 11.5)).foregroundStyle(PlannerStyle.soft)
                        }
                        .buttonStyle(.plain)
                    }
                } else if let task = agenda.task {
                    Button { withAnimation(.snappy) { model.tasks.toggle(task.id) } } label: {
                        Circle().stroke(Color.white.opacity(0.4), lineWidth: 1.5).frame(width: 13, height: 13).frame(width: 40, height: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Mark \(task.title) done")
                    Text(task.title).font(.system(size: 12.5)).lineLimit(1)
                    Spacer(minLength: 8)
                    Button { model.show(.tasks) } label: {
                        Text("\(agenda.open) left").font(.system(size: 11.5)).foregroundStyle(PlannerStyle.soft)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: IslandModel.agendaHeight)
            .contentShape(Rectangle())
            .onTapGesture { if agenda.meeting != nil { model.show(.meetings) } }
        }
    }

    private func when(_ meeting: Meeting) -> String {
        if meeting.isOn(at: model.minute) { return "now" }
        let minutes = Int((meeting.startsIn(from: model.minute) / 60).rounded(.up))
        return minutes < 60 ? "in \(minutes) min" : meeting.start.formatted(date: .omitted, time: .shortened)
    }
}
