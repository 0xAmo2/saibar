import Foundation
import Observation

/// A to-do added from the island.
struct TaskItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var created: Date
    var finished: Date?

    var isDone: Bool { finished != nil }
}

/// Tasks kept on this Mac. Finished ones stay until midnight, then go.
@MainActor
@Observable
final class TaskList {
    private(set) var items: [TaskItem] = []
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "tasks.items"

    init(defaults: UserDefaults = .standard, now: Date = Date()) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([TaskItem].self, from: data) {
            items = saved
        }
        tidy(now: now)
    }

    /// Open tasks, newest first, then today's finished ones.
    var sorted: [TaskItem] {
        items.filter { !$0.isDone }.sorted { $0.created > $1.created }
            + items.filter(\.isDone).sorted { ($0.finished ?? .distantPast) > ($1.finished ?? .distantPast) }
    }

    var open: [TaskItem] { sorted.filter { !$0.isDone } }

    func add(_ title: String, now: Date = Date()) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        items.append(TaskItem(title: title, created: now))
        save()
    }

    func toggle(_ id: TaskItem.ID, now: Date = Date()) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].finished = items[index].isDone ? nil : now
        save()
    }

    func remove(_ id: TaskItem.ID) {
        items.removeAll { $0.id == id }
        save()
    }

    /// Clears tasks finished before today.
    func tidy(now: Date = Date()) {
        let today = Calendar.current.startOfDay(for: now)
        let kept = items.filter { ($0.finished ?? now) >= today }
        guard kept.count != items.count else { return }
        items = kept
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(items), forKey: Self.key)
    }
}

/// A quick note written in the island.
struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var created: Date
}

/// Notes kept on this Mac, newest first.
@MainActor
@Observable
final class NoteBook {
    private(set) var notes: [Note] = []
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "notes.items"
    static let limit = 500

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([Note].self, from: data) {
            notes = saved
        }
    }

    @discardableResult
    func add(_ text: String, now: Date = Date()) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        notes.insert(Note(text: text, created: now), at: 0)
        if notes.count > Self.limit { notes.removeLast(notes.count - Self.limit) }
        save()
        return true
    }

    func remove(_ id: Note.ID) {
        notes.removeAll { $0.id == id }
        save()
    }

    /// Puts a deleted note back where it was, newest first.
    func restore(_ note: Note) {
        guard !notes.contains(where: { $0.id == note.id }) else { return }
        let index = notes.firstIndex { $0.created < note.created } ?? notes.count
        notes.insert(note, at: index)
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(notes), forKey: Self.key)
    }
}

/// Short labels for when something happened or will happen.
enum DayLabel {
    /// "Today", "Tomorrow", "Yesterday", a weekday within a week, otherwise "12 Dec".
    static func of(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case -6 ... -2, 2...6: return date.formatted(.dateTime.weekday(.abbreviated))
        default: return date.formatted(.dateTime.day().month(.abbreviated))
        }
    }

    /// The time for today, otherwise the day.
    static func moment(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        calendar.isDate(date, inSameDayAs: now) ? date.formatted(date: .omitted, time: .shortened) : of(date, now: now, calendar: calendar)
    }
}
