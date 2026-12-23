import AppKit
import EventKit
import Observation

/// An event from the Calendar app.
struct Meeting: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let calendar: String
    /// Red, green and blue of its calendar's colour.
    let color: [Double]
    let location: String?
    let link: URL?
    /// Zoom, Google Meet, Teams, Webex or FaceTime.
    let service: String?

    func startsIn(from now: Date) -> TimeInterval { start.timeIntervalSince(now) }
    func isOn(at now: Date) -> Bool { start <= now && now < end }
}

/// Upcoming meetings, read from the Calendar app with the user's permission.
@MainActor
@Observable
final class MeetingMonitor {
    enum Access { case notAsked, granted, denied }

    private(set) var access = Access.notAsked
    /// Meetings that haven't ended, in the next two days.
    private(set) var upcoming: [Meeting] = []
    /// Calendars to leave out, by identifier.
    var hidden: Set<String> {
        didSet {
            defaults.set(Array(hidden), forKey: "meetings.hidden")
            refresh()
        }
    }

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hidden = Set(defaults.stringArray(forKey: "meetings.hidden") ?? [])
        updateAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    private func updateAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .notAsked
        default: access = .denied
        }
    }

    /// Asks once; after a refusal, opens the Calendars privacy settings.
    func requestAccess() {
        if access == .denied {
            if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        Task {
            _ = try? await store.requestFullAccessToEvents()
            updateAccess()
            refresh()
        }
    }

    /// Calendars that hold events: identifier, title and colour.
    var calendars: [(id: String, title: String, color: [Double])] {
        guard access == .granted else { return [] }
        return store.calendars(for: .event)
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            .map { ($0.calendarIdentifier, $0.title, Self.rgb($0.cgColor)) }
    }

    func refresh(now: Date = Date()) {
        updateAccess()
        guard access == .granted else {
            upcoming = []
            return
        }
        let calendars = store.calendars(for: .event).filter { !hidden.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty else {
            upcoming = []
            return
        }
        let end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now)) ?? now
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-12 * 3600), end: end, calendars: calendars)
        let meetings = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now && $0.status != .canceled && !Self.declined($0) }
            .sorted { $0.startDate < $1.startDate }
            .prefix(30)
            .map { event in
                let link = Self.link(in: [event.url?.absoluteString, event.location, event.notes])
                return Meeting(id: event.eventIdentifier ?? UUID().uuidString, title: event.title ?? "Untitled",
                               start: event.startDate, end: event.endDate, calendar: event.calendar.title,
                               color: Self.rgb(event.calendar.cgColor),
                               location: link == nil ? event.location?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty : nil,
                               link: link?.url, service: link?.service)
            }
        if meetings != upcoming { upcoming = Array(meetings) }
    }

    /// Shows these meetings instead of the calendar's, for previews and tests.
    func use(_ meetings: [Meeting]) {
        access = .granted
        upcoming = meetings
    }

    /// The meeting on now, or the next one.
    func next(after now: Date) -> Meeting? {
        upcoming.first { $0.end > now }
    }

    private static func declined(_ event: EKEvent) -> Bool {
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }

    private static func rgb(_ color: CGColor?) -> [Double] {
        guard let color = color.flatMap({ NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }) else { return [0.36, 0.55, 0.94] }
        return [color.redComponent, color.greenComponent, color.blueComponent].map(Double.init)
    }

    nonisolated private static let services: [(host: String, name: String)] = [
        ("zoom.us", "Zoom"), ("zoomgov.com", "Zoom"), ("meet.google.com", "Google Meet"),
        ("teams.microsoft.com", "Teams"), ("teams.live.com", "Teams"), ("webex.com", "Webex"),
        ("facetime.apple.com", "FaceTime"),
    ]

    /// The first video call link in any of `texts`.
    nonisolated static func link(in texts: [String?]) -> (url: URL, service: String)? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for text in texts.compactMap({ $0 }) {
            let range = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, range: range) {
                guard let url = match.url, let host = url.host()?.lowercased(),
                      let service = services.first(where: { host == $0.host || host.hasSuffix("." + $0.host) }) else { continue }
                return (url, service.name)
            }
        }
        return nil
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
