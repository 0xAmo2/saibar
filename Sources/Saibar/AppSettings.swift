import Foundation
import Observation

/// User choices, saved between launches. To add one: add a property here and
/// its default in `reset`, then a control on the matching page in SettingsView.
@MainActor
@Observable
final class AppSettings {
    static let defaultPresets = [1, 5, 10, 25]

    /// The island's pages and their blocks.
    var layout: IslandLayout { didSet { save(try? JSONEncoder().encode(layout), "islandLayout") } }

    // Music
    var showMusic: Bool { didSet { save(showMusic, "showMusic") } }
    var musicBesideNotch: Bool { didSet { save(musicBesideNotch, "musicBesideNotch") } }
    var findArtwork: Bool { didSet { save(findArtwork, "findArtwork") } }

    // Timer
    var showTimer: Bool { didSet { save(showTimer, "showTimer") } }
    var timerBesideNotch: Bool { didSet { save(timerBesideNotch, "timerBesideNotch") } }
    var timerPresets: [Int] { didSet { save(timerPresets, "timerPresets") } }
    /// Name of a macOS alert sound, or empty for silence.
    var timerSound: String { didSet { save(timerSound, "timerSound") } }

    // Battery
    var showBattery: Bool { didSet { save(showBattery, "showBattery") } }
    var showCharging: Bool { didSet { save(showCharging, "showCharging") } }
    var lowBatteryAlert: Bool { didSet { save(lowBatteryAlert, "lowBatteryAlert") } }
    var lowBatteryLevel: Int { didSet { save(lowBatteryLevel, "lowBatteryLevel") } }

    // Clock and prayer times
    var showClock: Bool { didSet { save(showClock, "showClock") } }
    var prayerCity: String { didSet { save(prayerCity, "prayerCity") } }
    var prayerAlert: Bool { didSet { save(prayerAlert, "prayerAlert") } }

    // Planner
    var showTasks: Bool { didSet { save(showTasks, "showTasks") } }
    var showMeetings: Bool { didSet { save(showMeetings, "showMeetings") } }
    /// Minutes before a meeting that the closed island shows it; 0 for never.
    var meetingReminder: Int { didSet { save(meetingReminder, "meetingReminder") } }
    var showNotes: Bool { didSet { save(showNotes, "showNotes") } }
    /// Control-Option-N opens the island on Notes from any app.
    var noteShortcut: Bool { didSet { save(noteShortcut, "noteShortcut") } }

    // AI Agents
    var showPet: Bool { didSet { save(showPet, "showPet") } }
    var petInIsland: Bool { didSet { save(petInIsland, "petInIsland") } }
    /// Where Dana floats when she is on the screen.
    var petOrigin: CGPoint? { didSet { save(petOrigin.map { [Double($0.x), Double($0.y)] }, "petOrigin") } }
    /// Dana dresses up for National Day, Ramadan and Eid.
    var specialDays: Bool { didSet { save(specialDays, "specialDays") } }

    // Updates
    var checkForUpdates: Bool { didSet { save(checkForUpdates, "checkForUpdates") } }

    // General
    /// Closed island: hang below the notch instead of widening into the menu bar.
    var activityBelowNotch: Bool { didSet { save(activityBelowNotch, "activityBelowNotch") } }
    var openDelay: Double { didSet { save(openDelay, "openDelay") } }
    var haptics: Bool { didSet { save(haptics, "haptics") } }

    @ObservationIgnored private var observers: [() -> Void] = []
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        func load<T>(_ key: String, _ fallback: T) -> T { defaults.object(forKey: key) as? T ?? fallback }
        self.defaults = defaults
        showMusic = load("showMusic", true)
        musicBesideNotch = load("musicBesideNotch", true)
        findArtwork = load("findArtwork", true)
        showTimer = load("showTimer", true)
        timerBesideNotch = load("timerBesideNotch", true)
        layout = (defaults.data(forKey: "islandLayout")).flatMap { try? JSONDecoder().decode(IslandLayout.self, from: $0) } ?? .usual
        let presets = load("timerPresets", Self.defaultPresets)
        timerPresets = presets.count == Self.defaultPresets.count ? presets : Self.defaultPresets
        timerSound = load("timerSound", "Glass")
        showBattery = load("showBattery", true)
        showCharging = load("showCharging", true)
        lowBatteryAlert = load("lowBatteryAlert", true)
        lowBatteryLevel = load("lowBatteryLevel", 20)
        showClock = load("showClock", true)
        prayerCity = load("prayerCity", "Manama")
        prayerAlert = load("prayerAlert", false)
        showTasks = load("showTasks", true)
        showMeetings = load("showMeetings", true)
        meetingReminder = load("meetingReminder", 5)
        showNotes = load("showNotes", true)
        noteShortcut = load("noteShortcut", true)
        showPet = load("showPet", true)
        petInIsland = load("petInIsland", false)
        let origin = load("petOrigin", [Double]())
        petOrigin = origin.count == 2 ? CGPoint(x: origin[0], y: origin[1]) : nil
        specialDays = load("specialDays", true)
        checkForUpdates = load("checkForUpdates", true)
        activityBelowNotch = load("activityBelowNotch", false)
        openDelay = load("openDelay", 0.0)
        haptics = load("haptics", true)
    }

    func reset() {
        layout = .usual
        showMusic = true
        musicBesideNotch = true
        findArtwork = true
        showTimer = true
        timerBesideNotch = true
        timerPresets = Self.defaultPresets
        timerSound = "Glass"
        showBattery = true
        showCharging = true
        lowBatteryAlert = true
        lowBatteryLevel = 20
        showClock = true
        prayerCity = "Manama"
        prayerAlert = false
        showTasks = true
        showMeetings = true
        meetingReminder = 5
        showNotes = true
        noteShortcut = true
        showPet = true
        petInIsland = false
        petOrigin = nil
        specialDays = true
        checkForUpdates = true
        activityBelowNotch = false
        openDelay = 0
        haptics = true
    }

    func onChange(_ action: @escaping () -> Void) {
        observers.append(action)
    }

    private func save(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        observers.forEach { $0() }
    }
}
