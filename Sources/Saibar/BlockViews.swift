import SwiftUI

/// One block of a page, drawn for its kind, size and options.
struct BlockView: View {
    let model: IslandModel
    let block: Block

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: block.size == .full ? .top : .center)
            .clipped()
            .padding(.horizontal, hasCard ? 10 : 0)
            .padding(.vertical, hasCard ? 6 : 0)
            .background(hasCard ? Color.white.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 12))
    }

    /// Full pages and the list blocks fill their space without a card.
    private var hasCard: Bool {
        switch block.kind {
        case .sessions, .meetings, .tasks, .notes: block.size == .small || block.size == .wide
        case .limits: false
        default: block.size != .full
        }
    }

    @ViewBuilder private var content: some View {
        switch block.kind {
        case .dana: DanaBlock(model: model, block: block)
        case .limits: LimitsBlock(model: model, block: block)
        case .sessions: SessionsBlock(model: model, block: block)
        case .music: MusicBlock(music: model.music, block: block)
        case .timer: TimerBlock(timer: model.timer, presets: model.settings.timerPresets, size: block.size)
        case .battery: BatteryBlock(battery: model.battery)
        case .today: AgendaRow(model: model)
        case .meetings: MeetingsBlock(model: model, block: block)
        case .tasks: TasksBlock(model: model, block: block)
        case .notes: NotesBlock(model: model, block: block)
        case .clock: ClockBlock(settings: model.settings, block: block)
        case .prayer: PrayerBlock(settings: model.settings, block: block)
        }
    }
}

private struct DanaBlock: View {
    let model: IslandModel
    let block: Block

    var body: some View {
        if block.size == .small {
            HStack(spacing: 8) {
                DanaView(activity: model.agents.activity, supply: model.agents.supply, size: 40, look: model.danaLook)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.agents.headline).font(.system(size: 11.5, weight: .semibold))
                    Text(model.agents.forecast).font(.system(size: 10)).foregroundStyle(PlannerStyle.soft)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
        } else if block.size == .large {
            VStack(spacing: 8) {
                DanaView(activity: model.agents.activity, supply: model.agents.supply, size: 64, look: model.danaLook)
                Text(model.agents.headline).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if block.isOn("limits") {
                    HStack(spacing: 10) {
                        let usage = model.agents.usage.prefix(2)
                        if usage.isEmpty { LimitBar(title: "5h", window: nil); LimitBar(title: "Week", window: nil) }
                        ForEach(usage) { LimitBar($0) }
                    }
                }
            }
        } else {
            AgentRow(model: model, showsLimits: block.isOn("limits"))
        }
    }
}

private struct LimitsBlock: View {
    let model: IslandModel
    let block: Block

    var body: some View {
        let chosen = AgentKind.allCases.first { $0.name == block.value("agent") }
        if block.size == .tall && chosen == nil {
            VStack(spacing: 6) {
                ForEach(model.watchedAgents.prefix(3)) { LimitsCard(agent: $0, limits: model.agents.limits[$0]) }
            }
        } else {
            let agent = chosen ?? model.agents.usage.first?.agent ?? model.watchedAgents.first ?? .claude
            LimitsCard(agent: agent, limits: model.agents.limits[agent])
                .background(Color.clear)
        }
    }
}

private struct SessionsBlock: View {
    let model: IslandModel
    let block: Block

    var body: some View {
        let sessions = model.agents.sessions.sorted { rank($0) < rank($1) }
        switch block.size {
        case .full: IslandAgentsPage(model: model)
        case .wide, .small:
            if let first = sessions.first { SessionRow(session: first) }
            else { quiet }
        default:
            if sessions.isEmpty { quiet } else {
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(sessions) { SessionRow(session: $0) } }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private var quiet: some View {
        Text("No conversations right now").font(.system(size: 12)).foregroundStyle(PlannerStyle.faint)
    }

    private func rank(_ session: AgentMonitor.Session) -> Int {
        switch session.state {
        case .waiting: 0
        case .working: 1
        case .limited: 2
        case .done: 3
        case .idle: 4
        }
    }
}

private struct MusicBlock: View {
    let music: MusicController
    let block: Block

    var body: some View {
        switch block.size {
        case .small:
            HStack(spacing: 6) {
                if block.isOn("cover") { ArtworkView(image: music.artwork, size: 34, radius: 7) }
                if let track = music.nowPlaying, block.isOn("controls") {
                    Spacer(minLength: 0)
                    IconButton(symbol: track.isPlaying ? "pause.fill" : "play.fill",
                               label: track.isPlaying ? "Pause" : "Play") { music.send(.playPause) }
                    IconButton(symbol: "forward.fill", label: "Next") { music.send(.next) }
                } else {
                    Text(music.nowPlaying?.title ?? "Nothing playing").font(.system(size: 11.5)).lineLimit(2)
                    Spacer(minLength: 0)
                }
            }
        case .tall, .large:
            let wide = block.size == .large
            let layout = wide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 4))
            layout {
                if block.isOn("cover") { ArtworkView(image: music.artwork, size: wide ? 96 : 38, radius: wide ? 12 : 8) }
                VStack(alignment: wide ? .leading : .center, spacing: wide ? 3 : 1) {
                    if let track = music.nowPlaying {
                        Text(track.title).font(.system(size: wide ? 13 : 12, weight: .semibold))
                        Text(track.artist.isEmpty ? track.app : track.artist).font(.system(size: wide ? 11.5 : 10.5)).foregroundStyle(PlannerStyle.soft)
                        if block.isOn("controls") { MusicControls(music: music, track: track).padding(.top, wide ? 4 : 0).frame(height: wide ? nil : 24) }
                    } else {
                        Text("Nothing playing").font(.system(size: 12)).foregroundStyle(PlannerStyle.soft)
                    }
                }
                .lineLimit(1)
                if wide { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity)
        default:
            MusicRow(music: music, showsCover: block.isOn("cover"), showsControls: block.isOn("controls"))
        }
    }

}

private struct TimerBlock: View {
    let timer: CountdownTimer
    let presets: [Int]
    let size: BlockSize

    var body: some View {
        if size == .small {
            HStack(spacing: 6) {
                switch timer.phase {
                case .idle:
                    Image(systemName: "timer").foregroundStyle(.orange)
                    Spacer(minLength: 0)
                    ForEach(presets.suffix(2), id: \.self) { minutes in
                        Button { timer.start(minutes: minutes) } label: {
                            Text("\(minutes)m").font(.system(size: 11.5, weight: .semibold))
                                .frame(width: 36, height: 24)
                                .background(.white.opacity(0.14), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start \(minutes) minute timer")
                    }
                case .running, .paused:
                    Text(timer.label).font(.system(size: 17, weight: .semibold).monospacedDigit()).foregroundStyle(.orange)
                    Spacer(minLength: 0)
                    IconButton(symbol: timer.phase == .running ? "pause.fill" : "play.fill",
                               label: timer.phase == .running ? "Pause timer" : "Resume timer") { timer.togglePause() }
                case .finished:
                    Text("Time’s up").font(.system(size: 12, weight: .semibold)).foregroundStyle(.orange)
                    Spacer(minLength: 0)
                    IconButton(symbol: "checkmark", label: "Dismiss") { timer.cancel() }
                }
            }
        } else {
            TimerRow(timer: timer, presets: presets)
        }
    }
}

private struct BatteryBlock: View {
    let battery: BatteryMonitor

    var body: some View {
        let level = battery.level ?? 0
        let color: Color = battery.isPluggedIn ? .green : level <= 20 ? .red : .white
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.5), lineWidth: 1.2).frame(width: 30, height: 15)
                RoundedRectangle(cornerRadius: 2.5).fill(color).frame(width: max(2, 26 * CGFloat(level) / 100), height: 11).padding(.leading, 2)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("\(level)%").font(.system(size: 15, weight: .semibold).monospacedDigit())
                Text(battery.isPluggedIn ? "Charging" : "Battery").font(.system(size: 10)).foregroundStyle(PlannerStyle.soft)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MeetingsBlock: View {
    let model: IslandModel
    let block: Block

    var body: some View {
        let join = block.isOn("join")
        switch block.size {
        case .full: MeetingsPage(model: model, showsJoin: join)
        case .large: MeetingsPage(model: model, showsTitle: false, showsJoin: join)
        default:
            if model.meetings.access != .granted {
                Button("Allow calendar access") { model.meetings.requestAccess() }.buttonStyle(PillButton())
            } else if let next = model.meetings.next(after: model.minute) {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 1.5).fill(PlannerStyle.color(next.color)).frame(width: 3, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(next.title).font(.system(size: 12.5, weight: .semibold))
                        Text(DayLabel.of(next.start, now: model.minute) + " · " + next.start.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 10.5)).foregroundStyle(PlannerStyle.soft)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if join, block.size == .wide, let link = next.link {
                        Button("Join") { NSWorkspace.shared.open(link); model.close() }.buttonStyle(PillButton())
                    }
                }
            } else {
                Text("No meetings soon").font(.system(size: 12)).foregroundStyle(PlannerStyle.faint)
            }
        }
    }
}

private struct TasksBlock: View {
    let model: IslandModel
    let block: Block

    var body: some View {
        let add = block.isOn("add"), done = block.isOn("done")
        switch block.size {
        case .full: TasksPage(model: model, showsField: add, showsDone: done)
        case .large: TasksPage(model: model, showsTitle: false, showsField: add, showsDone: done)
        default:
            if add {
                TasksPage(model: model, showsTitle: false, showsList: false)
            } else if let task = model.tasks.open.first {
                TaskRow(model: model, task: task)
            } else {
                Text("All done").font(.system(size: 12)).foregroundStyle(PlannerStyle.faint)
            }
        }
    }
}

private struct NotesBlock: View {
    let model: IslandModel
    let block: Block

    var body: some View {
        let field = block.isOn("field")
        switch block.size {
        case .full: NotesPage(model: model, showsField: field)
        case .large: NotesPage(model: model, showsTitle: false, showsField: field)
        default:
            if field {
                NotesPage(model: model, showsTitle: false, showsList: false)
            } else {
                Text(model.notes.notes.first?.text ?? "No notes yet").font(.system(size: 12)).lineLimit(2)
                    .foregroundStyle(model.notes.notes.isEmpty ? PlannerStyle.faint : .white)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct ClockBlock: View {
    let settings: AppSettings
    let block: Block

    var body: some View {
        let city = PrayerCity.named(settings.prayerCity)
        let seconds = block.isOn("seconds")
        TimelineView(.periodic(from: .now, by: seconds ? 1 : 15)) { context in
            let now = context.date
            let format: Date.FormatStyle = seconds ? .dateTime.hour().minute().second() : .dateTime.hour().minute()
            VStack(alignment: block.size == .small ? .leading : .center, spacing: 2) {
                Text(now, format: format)
                    .font(.system(size: block.size == .small ? 22 : 40, weight: .medium, design: .rounded).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6)
                if block.isOn("hijri") {
                    Text(PrayerFormat.hijri(now, in: city.zone)).font(.system(size: block.size == .small ? 10 : 12))
                        .foregroundStyle(PlannerStyle.soft).lineLimit(1)
                }
                if block.size == .large {
                    Text(now, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 12)).foregroundStyle(PlannerStyle.soft)
                }
            }
            .frame(maxWidth: .infinity, alignment: block.size == .small ? .leading : .center)
        }
    }
}

private struct PrayerBlock: View {
    let settings: AppSettings
    let block: Block

    var body: some View {
        let city = PrayerCity.named(settings.prayerCity)
        TimelineView(.everyMinute) { context in
            let now = context.date
            let next = PrayerTimes.next(after: now, city: city, method: city.method)
            // After Isha this is tomorrow's list, so the next prayer is in it.
            let times = PrayerTimes(on: next?.time ?? now, city: city, method: city.method).times
            let showsAll = block.isOn("all") && block.size != .small
            VStack(spacing: 8) {
                if block.size != .wide || !showsAll {
                    HStack(alignment: .firstTextBaseline) {
                        if let next {
                            Text("\(next.prayer.rawValue) in").font(.system(size: 11.5)).foregroundStyle(PlannerStyle.soft)
                            Text(PrayerFormat.countdown(from: now, to: next.time))
                                .font(.system(size: block.size == .small ? 16 : 20, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(PlannerStyle.teal)
                        }
                        Spacer(minLength: 0)
                        if block.size != .small { Text(city.name).font(.system(size: 11.5)).foregroundStyle(PlannerStyle.soft) }
                    }
                    .lineLimit(1)
                }
                if showsAll {
                    HStack(spacing: block.size == .large ? 4 : 3) {
                        ForEach(Prayer.allCases) { prayer in
                            column(prayer, time: times[prayer], zone: city.zone, isNext: prayer == next?.prayer)
                        }
                    }
                }
            }
        }
    }

    private func column(_ prayer: Prayer, time: Date?, zone: TimeZone, isNext: Bool) -> some View {
        let roomy = block.size == .large
        return VStack(spacing: roomy ? 3 : 0) {
            if roomy { Text(prayer.arabic).font(.system(size: 12, weight: .medium)) }
            Text(time.map { PrayerFormat.clock($0, zone) } ?? "–").font(.system(size: roomy ? 14 : 12.5, weight: .semibold).monospacedDigit())
            Text(prayer.rawValue).font(.system(size: 9.5)).opacity(0.7)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .padding(.vertical, roomy ? 8 : 4)
        .foregroundStyle(isNext ? Color.black : .white.opacity(prayer == .sunrise ? 0.5 : 1))
        .background(isNext ? PlannerStyle.teal : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(prayer.rawValue), \(time.map { PrayerFormat.clock($0, zone) } ?? "unknown")")
    }
}

enum PrayerFormat {
    static func clock(_ time: Date, _ zone: TimeZone) -> String {
        var format = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()
        format.timeZone = zone
        return time.formatted(format)
    }

    static func countdown(from now: Date, to time: Date) -> String {
        let minutes = Int((time.timeIntervalSince(now) / 60).rounded(.up))
        return minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m"
    }

    static func hijri(_ date: Date, in zone: TimeZone) -> String {
        var format = Date.FormatStyle.dateTime.day().month(.wide).year()
        format.calendar = Calendar(identifier: .islamicUmmAlQura)
        format.timeZone = zone
        return date.formatted(format)
    }
}
