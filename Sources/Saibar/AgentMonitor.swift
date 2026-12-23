import Foundation
import Observation

/// Follows AI agents through the small status files written by the helper that
/// `AgentConnector` installs. The files hold only a state, a project name and
/// the usage limits: never prompts, code or replies.
@MainActor
@Observable
final class AgentMonitor {
    enum State: String, Decodable { case idle, working, waiting, done, limited }

    struct Session: Decodable, Equatable, Identifiable {
        var id: String
        var agent: AgentKind
        var project: String
        var state: State
        var updated: Double
        /// Bundle identifier of the app it runs in: a terminal, an editor or the agent's own app.
        var app: String?
        /// Codex only: its conversation log, which holds the usage limits.
        var transcript: String?

        init(id: String, agent: AgentKind = .claude, project: String, state: State, updated: Double, app: String? = nil, transcript: String? = nil) {
            (self.id, self.agent, self.project, self.state, self.updated, self.app, self.transcript) = (id, agent, project, state, updated, app, transcript)
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(String.self, forKey: .id)
            // Files from before other agents were added are Claude's.
            agent = (try? values.decode(AgentKind.self, forKey: .agent)) ?? .claude
            let project = try values.decode(String.self, forKey: .project)
            self.project = project.isEmpty ? agent.name : project
            state = try values.decode(State.self, forKey: .state)
            updated = try values.decode(Double.self, forKey: .updated)
            app = try? values.decode(String.self, forKey: .app)
            transcript = try? values.decode(String.self, forKey: .transcript)
        }

        private enum CodingKeys: String, CodingKey { case id, agent, project, state, updated, app, transcript }
    }

    struct Window: Codable, Equatable {
        var used: Double
        var resetsAt: Double
        var resetDate: Date { Date(timeIntervalSince1970: resetsAt) }
    }

    struct Limits: Codable, Equatable {
        var fiveHour: Window?
        var sevenDay: Window?

        var isEmpty: Bool { fiveHour == nil && sevenDay == nil }
    }

    /// One limit of one agent, for showing the ones closest to running out.
    struct Usage: Equatable, Identifiable {
        let agent: AgentKind
        let isWeek: Bool
        let window: Window

        var id: String { agent.rawValue + (isWeek ? "-week" : "-5h") }
        var title: String { "\(agent.name) \(isWeek ? "week" : "5h")" }
    }

    /// Dana's face: what the agents are doing.
    enum Activity { case sleeping, working, needsYou, happy }
    /// Dana's shine: how much of the limit is left.
    enum Supply { case plenty, low, empty }

    nonisolated static let defaultFolder = URL.applicationSupportDirectory.appending(path: "Saibar/agents")

    private(set) var sessions: [Session] = []
    /// Each agent's limits, where known.
    private(set) var limits: [AgentKind: Limits] = [:]
    /// One for every finished task, plus quest rewards. Never goes down:
    /// shopping is counted separately, in `Wardrobe`.
    private(set) var pearls: Int
    /// Tasks finished today, for the daily quest.
    private(set) var tasksToday: Int
    /// Whether a task has ever finished between midnight and 5 AM.
    private(set) var nightOwl: Bool

    /// The daily quest: finish this many tasks for a reward.
    static let questGoal = 3
    static let questReward = 3
    /// Moods being tried out from Settings, instead of the real ones.
    private(set) var preview: (activity: Activity, supply: Supply)?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var source: DispatchSourceFileSystemObject?
    @ObservationIgnored private var refreshTimer: Timer?
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    /// When Codex's log was last read for limits, so it's read only after it changes.
    @ObservationIgnored private var codexLogRead: (path: String, date: Date)?

    init(folder: URL = AgentMonitor.defaultFolder, defaults: UserDefaults = .standard) {
        self.folder = folder
        self.defaults = defaults
        pearls = defaults.integer(forKey: "pearls")
        nightOwl = defaults.bool(forKey: "nightOwl")
        tasksToday = defaults.string(forKey: "taskDay") == Self.dayKey(Date()) ? defaults.integer(forKey: "tasksToday") : 0
        if let data = defaults.data(forKey: "codexLimits"), let saved = try? JSONDecoder().decode(Limits.self, from: data) {
            limits[.codex] = saved
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()
        // The helper replaces files whole, which counts as a folder change.
        let descriptor = open(folder.path, O_EVTONLY)
        if descriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.reload() } }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            self.source = source
        }
        // Moods and limits also change just because time passes.
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    var activity: Activity {
        if let preview { return preview.activity }
        if sessions.contains(where: { $0.state == .waiting }) { return .needsYou }
        if sessions.contains(where: { $0.state == .working }) { return .working }
        if sessions.contains(where: { $0.state == .done }) { return .happy }
        return .sleeping
    }

    var supply: Supply {
        if let preview { return preview.supply }
        let used = usage.first?.window.used ?? 0
        if used >= 100 || sessions.contains(where: { $0.state == .limited }) { return .empty }
        return used >= 80 ? .low : .plenty
    }

    /// Every known limit, the closest to running out first.
    var usage: [Usage] {
        var all: [Usage] = []
        for (agent, limits) in limits {
            if let window = limits.fiveHour { all.append(Usage(agent: agent, isWeek: false, window: window)) }
            if let window = limits.sevenDay { all.append(Usage(agent: agent, isWeek: true, window: window)) }
        }
        return all.sorted { first, second in
            first.window.used != second.window.used ? first.window.used > second.window.used : first.id < second.id
        }
    }

    /// The session that needs you, if any.
    var needsYou: Session? { sessions.first { $0.state == .waiting } }

    /// One line on what is going on.
    var headline: String {
        // With several agents about, say which one; otherwise the project is clearer.
        let severalAgents = Set(sessions.map(\.agent)).count > 1
        func name(_ state: State) -> String {
            guard let session = sessions.first(where: { $0.state == state }) else { return "Claude" }
            return severalAgents ? session.agent.name : session.project
        }
        let working = sessions.filter { $0.state == .working }.count
        switch activity {
        case .needsYou: return "\(name(.waiting)) needs you"
        case .working: return working > 1 ? "\(working) agents working" : "Working on \(name(.working))"
        case .happy: return "\(name(.done)) is done"
        case .sleeping: return supply == .empty ? "Resting until the reset" : "All quiet"
        }
    }

    var forecast: String { Self.forecast(for: Array(limits.values), now: Date()) }

    /// Estimates when a limit runs out if use continues at the average pace
    /// since its window began.
    static func forecast(for limits: Limits, now: Date) -> String { forecast(for: [limits], now: now) }

    static func forecast(for all: [Limits], now: Date) -> String {
        func time(_ date: Date) -> String {
            Calendar.current.isDate(date, inSameDayAs: now)
                ? date.formatted(date: .omitted, time: .shortened)
                : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        }
        let windows = all.flatMap { limits in
            [(limits.fiveHour, 5 * 3600.0), (limits.sevenDay, 7 * 86400.0)].compactMap { window, length in window.map { ($0, length) } }
        }
        guard !windows.isEmpty else { return "No forecast yet" }

        // Only the last window to reset matters once any of them is full.
        if let full = windows.map(\.0).filter({ $0.used >= 100 }).max(by: { $0.resetsAt < $1.resetsAt }) {
            return "Shell opens again at \(time(full.resetDate))"
        }
        let runsOut = windows.compactMap { window, length -> Date? in
            let elapsed = length - window.resetDate.timeIntervalSince(now)
            // Too early or too little use to judge the pace.
            guard elapsed > length * 0.05, window.used >= 5 else { return nil }
            let date = now.addingTimeInterval((100 - window.used) / (window.used / elapsed))
            return date < window.resetDate ? date : nil
        }.min()
        return runsOut.map { "Shell closes around \(time($0))" } ?? "Plenty left until the reset"
    }

    func showPreview(_ activity: Activity, _ supply: Supply) {
        preview = (activity, supply)
        previewTask?.cancel()
        previewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.preview = nil
        }
    }

    private func collectPearl(finished: Double) {
        guard finished > defaults.double(forKey: "lastPearl") else { return }
        defaults.set(finished, forKey: "lastPearl")
        let date = Date(timeIntervalSince1970: finished)
        let day = Self.dayKey(date)
        tasksToday = defaults.string(forKey: "taskDay") == day ? tasksToday + 1 : 1
        defaults.set(day, forKey: "taskDay")
        defaults.set(tasksToday, forKey: "tasksToday")
        pearls += tasksToday == Self.questGoal ? 1 + Self.questReward : 1
        defaults.set(pearls, forKey: "pearls")
        if Calendar.current.component(.hour, from: date) < 5 {
            nightOwl = true
            defaults.set(true, forKey: "nightOwl")
        }
    }

    private static func dayKey(_ date: Date) -> String {
        let day = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)"
    }

    func reload(now: Date = Date()) {
        if tasksToday > 0 && defaults.string(forKey: "taskDay") != Self.dayKey(now) { tasksToday = 0 }
        let time = now.timeIntervalSince1970
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var found: [Session] = []
        for file in files where file.pathExtension == "json" && file.lastPathComponent != "limits.json" {
            guard let data = try? Data(contentsOf: file),
                  var session = try? JSONDecoder().decode(Session.self, from: data) else { continue }
            if session.state == .done { collectPearl(finished: session.updated) }
            let age = time - session.updated
            if age > 86400 {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            // Moods wear off: a finished task after a minute, and work that
            // went silent (a closed terminal, say) after ten.
            if session.state == .done && age > 60 { session.state = .idle }
            if session.state == .working && age > 600 { session.state = .idle }
            if session.state == .waiting && age > 3600 { session.state = .idle }
            if session.state == .limited && age > 600 { session.state = .idle }
            found.append(session)
        }
        found.sort { $0.updated > $1.updated }
        if found != sessions { sessions = found }

        var all: [AgentKind: Limits] = [:]
        if let data = try? Data(contentsOf: folder.appending(path: "limits.json")),
           let saved = try? JSONDecoder().decode(Limits.self, from: data) {
            all[.claude] = saved
        }
        if let codex = readCodexLimits(from: found) ?? limits[.codex] { all[.codex] = codex }
        if let antigravity = limits[.antigravity] { all[.antigravity] = antigravity }
        // Windows that have reset no longer count.
        for (agent, saved) in all {
            let current = Limits(fiveHour: saved.fiveHour.flatMap { $0.resetsAt > time ? $0 : nil },
                                 sevenDay: saved.sevenDay.flatMap { $0.resetsAt > time ? $0 : nil })
            all[agent] = current.isEmpty ? nil : current
        }
        if all != limits { limits = all }
    }

    /// Sets limits from another source, such as Antigravity's usage command.
    func setLimits(_ new: Limits?, for agent: AgentKind) {
        if agent == .codex, let new { defaults.set(try? JSONEncoder().encode(new), forKey: "codexLimits") }
        guard limits[agent] != new else { return }
        limits[agent] = new?.isEmpty == true ? nil : new
    }

    /// Reads the newest Codex conversation's log, when it has changed.
    private func readCodexLimits(from sessions: [Session]) -> Limits? {
        guard let path = sessions.first(where: { $0.agent == .codex && $0.transcript != nil })?.transcript,
              let date = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date,
              codexLogRead?.path != path || codexLogRead?.date != date else { return nil }
        codexLogRead = (path, date)
        guard let found = Self.codexLimits(inLogAt: URL(fileURLWithPath: path)) else { return nil }
        defaults.set(try? JSONEncoder().encode(found), forKey: "codexLimits")
        return found
    }

    /// The last usage limits in a Codex log: lines of JSON where `rate_limits`
    /// holds `primary` and `secondary` windows with `used_percent`,
    /// `window_minutes` and `resets_at`. Only the end of the file is read.
    nonisolated static func codexLimits(inLogAt url: URL) -> Limits? {
        guard url.pathExtension == "jsonl", let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        let size = (try? file.seekToEnd()) ?? 0
        try? file.seek(toOffset: size > 262_144 ? size - 262_144 : 0)
        guard let data = try? file.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)),
                  let limits = find("rate_limits", in: object) as? [String: Any] else { continue }
            var result = Limits()
            for key in ["primary", "secondary"] {
                guard let window = limits[key] as? [String: Any],
                      let used = (window["used_percent"] as? NSNumber)?.doubleValue else { continue }
                let minutes = (window["window_minutes"] as? NSNumber)?.doubleValue
                let resets = (window["resets_at"] as? NSNumber)?.doubleValue
                    ?? (window["resets_in_seconds"] as? NSNumber).map { Date().timeIntervalSince1970 + $0.doubleValue }
                guard let resets else { continue }
                let value = Window(used: used, resetsAt: resets)
                if let minutes { minutes <= 600 ? (result.fiveHour = value) : (result.sevenDay = value) }
                else if key == "primary" { result.fiveHour = value } else { result.sevenDay = value }
            }
            if !result.isEmpty { return result }
        }
        return nil
    }

    private nonisolated static func find(_ key: String, in object: Any) -> Any? {
        if let dictionary = object as? [String: Any] {
            if let value = dictionary[key] { return value }
            for value in dictionary.values { if let found = find(key, in: value) { return found } }
        } else if let array = object as? [Any] {
            for value in array { if let found = find(key, in: value) { return found } }
        }
        return nil
    }
}
