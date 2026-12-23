import AppKit
import Observation
import SwiftUI

/// Size of the physical notch, or of the stand-in drawn on displays without one.
struct NotchMetrics: Equatable {
    var width: CGFloat = 185
    var height: CGFloat = 32
    var isPhysical = false

    init() {}

    init(screen: NSScreen) {
        guard screen.safeAreaInsets.top > 0,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else {
            height = max(24, screen.frame.maxY - screen.visibleFrame.maxY)
            return
        }
        width = screen.frame.width - left.width - right.width
        height = screen.safeAreaInsets.top
        isPhysical = true
    }
}

@MainActor
@Observable
final class IslandModel {
    /// What the collapsed island shows on either side of the notch.
    enum Activity { case charging, lowBattery, timerDone, prayer, update, noteSaved, agentNeedsYou, meeting, timer, music, agent }

    static let panelSize = CGSize(width: 500, height: 380)
    /// Kept narrow: menus and menu bar icons sit right beside the notch.
    static let wingWidth: CGFloat = 40
    static let dropHeight: CGFloat = 24
    static let dotsHeight: CGFloat = 14
    /// Height of the "up next" row on the first page.
    static let agendaHeight: CGFloat = 22
    /// A row of the page grid, and the space between blocks.
    static let rowHeight: CGFloat = 54
    static let gap: CGFloat = 6
    /// Width of the open island, and of a page inside it.
    static let expandedWidth: CGFloat = 420
    static let pageWidth: CGFloat = expandedWidth - 44

    /// A page as the island shows it: the blocks with something to show.
    struct ShownPage: Identifiable, Equatable {
        let id: UUID
        let name: String
        let blocks: [Block]
        let placements: [Placement]

        init(id: UUID, name: String, blocks: [Block]) {
            self.id = id
            self.name = name
            self.blocks = blocks
            placements = IslandLayout.pack(blocks) ?? []
        }

        func contains(_ kind: BlockKind) -> Bool { blocks.contains { $0.kind == kind } }
    }

    /// The Notes page the shortcut opens when no page has a Notes block.
    static let notesSheet = ShownPage(id: UUID(uuidString: "5A1BA400-0000-4000-8000-000000000001")!, name: "Notes",
                                      blocks: [{ var block = Block(.notes, .full); block.id = UUID(uuidString: "5A1BA400-0000-4000-8000-000000000002")!; return block }()])
    static let emptyPage = ShownPage(id: UUID(uuidString: "5A1BA400-0000-4000-8000-000000000003")!, name: "Island", blocks: [])

    var notch = NotchMetrics()
    var isExpanded = false {
        didSet {
            if isExpanded && !oldValue && !isPinned {
                if settings.layout.opensOnFirst { lastPage = pages.first?.id }
                // Open where whatever wants attention is.
                if timer.phase == .finished { reveal(.timer) }
                else if showsPet && agents.activity == .needsYou { if !reveal(.dana) { reveal(.sessions) } }
                else if activity == .meeting { reveal(.meetings) }
            }
            if !isExpanded {
                isPinned = false
                isTyping = false
                showsNotesSheet = false
            }
        }
    }
    /// Kept open without the pointer: opened by the note shortcut.
    var isPinned = false
    /// A text field in the island is being edited.
    var isTyping = false
    /// What's typed and not yet saved, kept while the island is closed.
    var noteDraft = ""
    var taskDraft = ""
    /// Bumped to put the cursor in the note field.
    private(set) var noteFocus = 0
    private var lastPage: UUID?
    /// The shortcut asked for Notes and no page has them.
    private var showsNotesSheet = false
    /// Shown for a few seconds in place of anything else.
    private(set) var alert: Activity?

    let settings: AppSettings
    let battery = BatteryMonitor()
    let timer = CountdownTimer()
    let music = MusicController()
    let agents: AgentMonitor
    let wardrobe: Wardrobe
    let updater: Updater
    let tasks: TaskList
    let notes: NoteBook
    let meetings: MeetingMonitor
    /// The prayer being announced, while `alert` is `.prayer`.
    private(set) var announcedPrayer: Prayer?
    /// The current minute, so looks that depend on the date or hour change on time.
    private(set) var minute = Date()

    @ObservationIgnored private var alertTask: Task<Void, Never>?
    @ObservationIgnored private var warnedLowBattery = false
    @ObservationIgnored private var clockTimer: Timer?
    @ObservationIgnored private var lastAnnounced: Date?
    @ObservationIgnored private var checksForUpdates: Bool?

    @ObservationIgnored var openSettings: () -> Void = {}
    /// Closes the island, giving the keyboard back to the app in front.
    @ObservationIgnored var close: () -> Void = {}

    init(settings: AppSettings, agents: AgentMonitor? = nil, wardrobe: Wardrobe? = nil, updater: Updater? = nil,
         tasks: TaskList? = nil, notes: NoteBook? = nil, meetings: MeetingMonitor? = nil) {
        self.settings = settings
        self.tasks = tasks ?? TaskList()
        self.notes = notes ?? NoteBook()
        self.meetings = meetings ?? MeetingMonitor()
        self.agents = agents ?? AgentMonitor()
        self.wardrobe = wardrobe ?? Wardrobe()
        self.updater = updater ?? Updater()
        battery.onPluggedIn = { [weak self] in
            guard let self, self.settings.showCharging else { return }
            self.flash(.charging, seconds: 3)
        }
        battery.onUpdate = { [weak self] in self?.checkBattery() }
        settings.onChange { [weak self] in self?.applySettings() }
        self.updater.onFound = { [weak self] _ in self?.flash(.update, seconds: 6) }
        applySettings()
        let clock = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(clock, forMode: .common)
        clockTimer = clock
    }

    private func tick(now: Date = Date()) {
        if !Calendar.current.isDate(now, equalTo: minute, toGranularity: .minute) {
            if !Calendar.current.isDate(now, inSameDayAs: minute) { tasks.tidy(now: now) }
            minute = now
            if settings.showMeetings { meetings.refresh(now: now) }
            readAntigravityUsage(now: now)
            readCodexUsage(now: now)
        }
        guard settings.prayerAlert else { return }
        let city = PrayerCity.named(settings.prayerCity)
        // Announced during the first two minutes of its time, once.
        let due = PrayerTimes(on: now, city: city, method: city.method).times
            .filter { $0.key != .sunrise && now >= $0.value && now.timeIntervalSince($0.value) < 120 }
            .max { $0.value < $1.value }
        guard let due, lastAnnounced != due.value else { return }
        lastAnnounced = due.value
        announcedPrayer = due.key
        flash(.prayer, seconds: 20)
    }

    /// What Dana wears right now.
    var danaLook: DanaLook {
        let special = settings.specialDays ? SpecialDay.on(minute, in: PrayerCity.named(settings.prayerCity)) : nil
        return wardrobe.look(earned: agents.pearls, special: special,
                             playingMusic: settings.showMusic && music.nowPlaying?.isPlaying == true,
                             timing: timer.phase == .running, now: minute)
    }

    private func applySettings() {
        music.isEnabled = settings.showMusic
        music.findsArtwork = settings.findArtwork
        timer.sound = settings.timerSound
        if !settings.showTimer { timer.cancel() }
        checkBattery()
        if checksForUpdates != settings.checkForUpdates {
            checksForUpdates = settings.checkForUpdates
            updater.schedule(enabled: settings.checkForUpdates)
        }
    }

    private func checkBattery() {
        batteryChanged(level: battery.level, isPluggedIn: battery.isPluggedIn)
    }

    var activity: Activity? {
        if let alert { return alert }
        if timer.phase == .finished { return .timerDone }
        if showsPet && agents.activity == .needsYou { return .agentNeedsYou }
        if reminder != nil { return .meeting }
        if timer.phase != .idle && settings.timerBesideNotch { return .timer }
        if settings.musicBesideNotch && music.nowPlaying?.isPlaying == true { return .music }
        return showsPet ? .agent : nil
    }

    /// Agents with Saibar's hooks, checked when Settings changes them.
    private(set) var connectedAgents: [AgentKind] = AgentKind.allCases.filter { AgentConnector($0).isConnected }

    /// Agents to show: connected ones, and any with conversations or known limits.
    var watchedAgents: [AgentKind] {
        AgentKind.allCases.filter { kind in
            connectedAgents.contains(kind) || agents.limits[kind] != nil || agents.sessions.contains { $0.agent == kind }
        }
    }

    func refreshConnections() {
        let now = AgentKind.allCases.filter { AgentConnector($0).isConnected }
        if now != connectedAgents { connectedAgents = now }
        if !now.contains(.antigravity) { agents.setLimits(nil, for: .antigravity) }
        readAntigravityUsage()
        readCodexUsage()
    }

    @ObservationIgnored private var lastCodexRead = Date.distantPast

    /// Codex's limits, asked of Codex every five minutes while it's connected.
    private func readCodexUsage(now: Date = Date()) {
        guard connectedAgents.contains(.codex), now.timeIntervalSince(lastCodexRead) > 290 else { return }
        lastCodexRead = now
        Task { [weak self] in
            guard let limits = await CodexUsage.read() else { return }
            self?.agents.setLimits(limits, for: .codex)
        }
    }

    @ObservationIgnored private var lastUsageRead = Date.distantPast

    /// Antigravity's limits, read every five minutes when its tool is installed.
    private func readAntigravityUsage(now: Date = Date()) {
        guard connectedAgents.contains(.antigravity), AntigravityUsage.tool != nil,
              now.timeIntervalSince(lastUsageRead) > 290 else { return }
        lastUsageRead = now
        Task { [weak self] in
            let limits = await AntigravityUsage.read()
            self?.agents.setLimits(limits, for: .antigravity)
        }
    }

    /// The meeting the closed island reminds you of: starting within the
    /// chosen minutes, or in its first five.
    var reminder: Meeting? {
        guard settings.showMeetings, settings.meetingReminder > 0,
              let next = meetings.next(after: minute) else { return nil }
        let wait = next.startsIn(from: minute)
        return wait <= Double(settings.meetingReminder * 60) && wait > -300 ? next : nil
    }

    /// The first page's line: the next meeting today, and the first task.
    var agenda: (meeting: Meeting?, task: TaskItem?, open: Int)? {
        let meeting = settings.showMeetings ? meetings.next(after: minute).flatMap {
            Calendar.current.isDate($0.start, inSameDayAs: minute) || $0.start < minute ? $0 : nil
        } : nil
        let open = settings.showTasks ? tasks.open : []
        guard meeting != nil || !open.isEmpty else { return nil }
        return (meeting, open.first, open.count)
    }

    /// Opens the island on Notes with the cursor ready, from any app.
    func startNote() {
        guard settings.showNotes else { return }
        isPinned = true
        if !reveal(.notes) {
            showsNotesSheet = true
            lastPage = Self.notesSheet.id
        }
        noteFocus += 1
    }

    /// Saves a note; one started with the shortcut closes the island after.
    func saveNote(_ text: String) -> Bool {
        guard notes.add(text) else { return false }
        if isPinned {
            close()
            flash(.noteSaved, seconds: 2)
        }
        return true
    }

    /// The rope hangs from the closed notch, wherever Dana is.
    var tugsRope: Bool { settings.showPet && !isExpanded && agents.activity == .needsYou }

    /// Whether Dana is in the island, not floating on the screen.
    var showsPet: Bool { settings.showPet && settings.petInIsland }

    /// Idle on a notched display: nothing may show around the real notch.
    var isHiddenBehindNotch: Bool {
        notch.isPhysical && !isExpanded && activity == nil
    }

    /// Whether a kind of block has something to show, given what's turned on.
    func isAvailable(_ kind: BlockKind) -> Bool {
        switch kind {
        case .dana: settings.showPet
        case .limits, .sessions: settings.showPet && !watchedAgents.isEmpty
        case .music: settings.showMusic
        case .timer: settings.showTimer
        case .battery: settings.showBattery && battery.level != nil
        case .today: agenda != nil
        case .meetings: settings.showMeetings
        case .tasks: settings.showTasks
        case .notes: settings.showNotes
        case .clock, .prayer: settings.showClock
        }
    }

    /// Pages with something to show, in order.
    var pages: [ShownPage] {
        var list = settings.layout.pages.filter(\.isShown).compactMap { page -> ShownPage? in
            let blocks = page.blocks.filter { isAvailable($0.kind) }
            guard !blocks.isEmpty, IslandLayout.fits(blocks) else { return nil }
            return ShownPage(id: page.id, name: page.name, blocks: blocks)
        }
        if showsNotesSheet && !list.contains(where: { $0.contains(.notes) }) { list.append(Self.notesSheet) }
        return list.isEmpty ? [Self.emptyPage] : list
    }

    /// The open page, kept for next time.
    var page: ShownPage {
        let pages = pages
        return pages.first { $0.id == lastPage } ?? pages[0]
    }

    func show(_ id: UUID) {
        guard id != page.id else { return }
        withAnimation(.snappy(duration: 0.3)) { lastPage = id }
    }

    /// Opens the page with a block of this kind, preferring the biggest one.
    func show(_ kind: BlockKind) { reveal(kind) }

    @discardableResult
    private func reveal(_ kind: BlockKind) -> Bool {
        let best = pages.compactMap { page in page.blocks.filter { $0.kind == kind }.map(\.size.cells).max().map { (page, $0) } }
            .max { $0.1 < $1.1 }?.0
        guard let best else { return false }
        if lastPage != best.id { withAnimation(.snappy(duration: 0.3)) { lastPage = best.id } }
        return true
    }

    /// Moves by `step` pages, stopping at either end.
    func turnPage(by step: Int) {
        let pages = pages
        guard let index = pages.firstIndex(where: { $0.id == page.id }), pages.indices.contains(index + step) else { return }
        show(pages[index + step].id)
    }

    /// Height of a grid of this many rows.
    static func gridHeight(rows: Int) -> CGFloat {
        CGFloat(rows) * rowHeight + CGFloat(max(0, rows - 1)) * gap
    }

    /// Visible size of the island body. Every page gets the same height, so
    /// turning one never pulls the island out from under the pointer.
    var size: CGSize {
        if isExpanded {
            let pages = pages
            let rows = max(1, pages.map { $0.placements.map { $0.row + $0.size.rows }.max() ?? 0 }.max() ?? 1)
            return CGSize(width: Self.expandedWidth,
                          height: notch.height + 4 + Self.gridHeight(rows: rows) + 8 + (pages.count > 1 ? Self.dotsHeight : 0))
        }
        if activity == nil { return CGSize(width: notch.width, height: notch.height) }
        return settings.activityBelowNotch
            ? CGSize(width: notch.width, height: notch.height + Self.dropHeight)
            : CGSize(width: notch.width + Self.wingWidth * 2, height: notch.height)
    }

    /// Where the pointer opens or keeps open the island. The part below a
    /// closed notch is left out, so windows under it still get their clicks.
    var hoverSize: CGSize {
        isExpanded ? size : CGSize(width: size.width, height: notch.height)
    }

    private func flash(_ activity: Activity, seconds: Double) {
        alert = activity
        alertTask?.cancel()
        alertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.alert = nil
        }
    }

    /// Warns once each time the battery drops to the chosen level.
    func batteryChanged(level: Int?, isPluggedIn: Bool) {
        guard let level, !isPluggedIn, level <= settings.lowBatteryLevel else {
            warnedLowBattery = false
            return
        }
        guard settings.lowBatteryAlert, !warnedLowBattery else { return }
        warnedLowBattery = true
        flash(.lowBattery, seconds: 5)
    }
}
