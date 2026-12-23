import SwiftUI

/// Notch outline: flares into the top screen edge, rounded at the bottom.
struct IslandShape: Shape {
    var flare: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        let left = r.minX + flare, right = r.maxX - flare
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: left, y: r.minY + flare), control: CGPoint(x: left, y: r.minY))
        p.addLine(to: CGPoint(x: left, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: left + radius, y: r.maxY), control: CGPoint(x: left, y: r.maxY))
        p.addLine(to: CGPoint(x: right - radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: right, y: r.maxY - radius), control: CGPoint(x: right, y: r.maxY))
        p.addLine(to: CGPoint(x: right, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: right, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct IslandView: View {
    let model: IslandModel

    var body: some View {
        let hidden = model.isHiddenBehindNotch
        // Slightly smaller than the notch, so no edge or corner peeks out.
        let size = hidden ? CGSize(width: model.size.width - 2, height: model.size.height - 1) : model.size
        let flare: CGFloat = model.isExpanded ? 10 : hidden ? 0 : 5
        let shape = IslandShape(flare: flare, radius: model.isExpanded ? 26 : hidden ? 12 : 10)

        ZStack(alignment: .top) {
            shape.fill(.black)
            if model.isExpanded {
                ExpandedView(model: model)
                    .frame(width: size.width, height: size.height)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
            } else if let activity = model.activity {
                CompactView(model: model, activity: activity)
                    .frame(height: model.settings.activityBelowNotch ? IslandModel.dropHeight : size.height)
                    .frame(width: size.width, height: size.height, alignment: .bottom)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width + flare * 2, height: size.height)
        .clipShape(shape)
        .overlay(alignment: .bottom) {
            if model.tugsRope { RopeView().offset(y: 54).transition(.move(edge: .top).combined(with: .opacity)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.38, dampingFraction: 0.78), value: model.isExpanded)
        .animation(.spring(response: 0.38, dampingFraction: 0.78), value: model.activity)
        .animation(.spring(response: 0.5, dampingFraction: 0.6), value: model.tugsRope)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

/// Collapsed content: one item at each end, beside or below the notch.
private struct CompactView: View {
    let model: IslandModel
    let activity: IslandModel.Activity

    var body: some View {
        HStack(spacing: 0) {
            leading.frame(width: IslandModel.wingWidth)
            Spacer(minLength: 0)
            trailing.padding(.trailing, 5).frame(width: IslandModel.wingWidth)
        }
        .font(.system(size: 12, weight: .semibold).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private var dana: some View {
        DanaView(activity: model.agents.activity, supply: model.agents.supply, size: model.settings.activityBelowNotch ? 24 : 30,
                 look: model.danaLook, extras: false)
    }

    @ViewBuilder private var leading: some View {
        switch activity {
        case .charging: Image(systemName: "bolt.fill").foregroundStyle(.green)
        case .lowBattery: Image(systemName: "battery.25percent").foregroundStyle(.red)
        case .timerDone: Image(systemName: "bell.fill").foregroundStyle(.orange)
        case .prayer: Image(systemName: "moon.stars.fill").foregroundStyle(Color(red: 0.45, green: 0.86, blue: 0.82))
        case .update: Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color(red: 0.45, green: 0.86, blue: 0.82))
        case .noteSaved: Image(systemName: "checkmark").foregroundStyle(Color(red: 0.45, green: 0.86, blue: 0.82))
        case .meeting:
            if let meeting = model.reminder {
                HStack(spacing: 3) {
                    Circle().fill(PlannerStyle.color(meeting.color)).frame(width: 6, height: 6)
                    Text(meeting.isOn(at: model.minute) ? "Now" : "\(max(1, Int((meeting.startsIn(from: model.minute) / 60).rounded(.up))))m")
                        .foregroundStyle(PlannerStyle.color(meeting.color))
                }
            }
        case .timer: Image(systemName: "timer").foregroundStyle(.orange)
        case .agent, .agentNeedsYou: dana
        case .music: ArtworkView(image: model.music.artwork, size: model.settings.activityBelowNotch ? 18 : 22, radius: 5)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity {
        case .charging: Text("\(model.battery.level ?? 0)%").foregroundStyle(.green)
        case .lowBattery: Text("\(model.battery.level ?? 0)%").foregroundStyle(.red)
        case .timerDone: Text("Done").foregroundStyle(.orange)
        case .prayer: Text(model.announcedPrayer?.arabic ?? "").foregroundStyle(Color(red: 0.45, green: 0.86, blue: 0.82))
        case .update: Text("New").foregroundStyle(Color(red: 0.45, green: 0.86, blue: 0.82))
        case .noteSaved: Text("Saved").foregroundStyle(Color(red: 0.45, green: 0.86, blue: 0.82))
        case .meeting:
            if let meeting = model.reminder {
                if meeting.link != nil && !meeting.isOn(at: model.minute) {
                    Text("Join").font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(PlannerStyle.teal, in: Capsule())
                } else {
                    Text(meeting.title).foregroundStyle(.white.opacity(0.8))
                }
            }
        case .timer: Text(model.timer.label).foregroundStyle(.orange)
        case .agentNeedsYou:
            // With several agents, the badge says which one wants you.
            if let agent = model.agents.needsYou?.agent, model.watchedAgents.count > 1 {
                HStack(spacing: 2) {
                    AgentBadge(agent: agent, size: 14)
                    Text("?").foregroundStyle(.orange)
                }
                .accessibilityLabel("\(agent.name) needs you")
            } else {
                Text("You?").foregroundStyle(.orange)
            }
        case .agent:
            if let used = model.agents.usage.first?.window.used {
                Text("\(Int(used.rounded()))%").foregroundStyle(used >= 80 ? .orange : .white)
            }
        case .music:
            if model.showsPet {
                dana
            } else {
                Image(systemName: "waveform").symbolEffect(.variableColor.iterative, options: .repeating)
            }
        }
    }
}

private struct ExpandedView: View {
    let model: IslandModel

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 22).frame(height: model.notch.height)
            PagesView(model: model, width: model.size.width)
        }
        .padding(.bottom, 6)
    }

    // Sits beside the camera, so the middle stays empty.
    private var header: some View {
        HStack {
            TimelineView(.everyMinute) { context in
                Text(context.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
            }
            Spacer()
            if model.settings.showBattery, let level = model.battery.level {
                HStack(spacing: 4) {
                    if model.battery.isPluggedIn { Image(systemName: "bolt.fill") }
                    Text("\(level)%")
                }
                .foregroundStyle(model.battery.isPluggedIn ? .green : level <= 20 ? .red : .white)
            }
            Button { model.openSettings() } label: {
                Image(systemName: "gearshape.fill")
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.6))
            .accessibilityLabel("Settings")
        }
        .font(.system(size: 12, weight: .medium).monospacedDigit())
    }
}

/// Dana and the agents, music, and the timer.
struct NowPage: View {
    let model: IslandModel

    var body: some View {
        VStack(spacing: 14) {
            if model.settings.showPet {
                AgentRow(model: model)
                if model.settings.showMusic || model.settings.showTimer || model.agenda != nil { separator }
            }
            if model.settings.showMusic {
                MusicRow(music: model.music)
                if model.settings.showTimer || model.agenda != nil { separator }
            }
            if model.settings.showTimer {
                TimerRow(timer: model.timer, presets: model.settings.timerPresets)
                if model.agenda != nil { separator }
            }
            AgendaRow(model: model)
        }
    }

    private var separator: some View {
        Divider().overlay(.white.opacity(0.15))
    }
}

/// Dana, what the agents are doing, and the limits.
private struct AgentRow: View {
    let model: IslandModel

    var body: some View {
        HStack(spacing: 12) {
            if model.settings.petInIsland {
                DanaView(activity: model.agents.activity, supply: model.agents.supply, size: 56, look: model.danaLook)
            } else {
                Image(systemName: "fossil.shell").font(.system(size: 20)).foregroundStyle(.white.opacity(0.5)).frame(width: 48)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.agents.headline).font(.system(size: 13, weight: .semibold))
                HStack(spacing: 4) {
                    // Badges of the agents in conversations, when there are several.
                    let busy = AgentKind.allCases.filter { kind in model.agents.sessions.contains { $0.agent == kind } }
                    if busy.count > 1 { ForEach(busy) { AgentBadge(agent: $0, size: 13) } }
                    Text(model.agents.forecast)
                }
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            VStack(spacing: 6) {
                let usage = model.agents.usage.prefix(2)
                if usage.isEmpty {
                    LimitBar(title: "5h", window: nil)
                    LimitBar(title: "Week", window: nil)
                }
                ForEach(usage) { LimitBar($0) }
            }
            .frame(width: 112)
            IconButton(symbol: model.settings.petInIsland ? "arrow.down.forward" : "arrow.up.backward",
                       label: model.settings.petInIsland ? "Let Dana out" : "Call Dana in") {
                model.settings.petInIsland.toggle()
            }
        }
        .frame(height: 56)
    }
}

/// Song cover cropped to a square, or a music note when there is none.
private struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Color.white.opacity(0.12)
                Image(systemName: "music.note").font(.system(size: size * 0.45))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .accessibilityHidden(true)
    }
}

private struct MusicRow: View {
    let music: MusicController

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(image: music.artwork, size: 48, radius: 9)
            if let track = music.nowPlaying {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.system(size: 13, weight: .semibold))
                    Text(track.artist.isEmpty ? track.app : track.artist)
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                IconButton(symbol: "backward.fill", label: "Previous") { music.send(.previous) }
                IconButton(symbol: track.isPlaying ? "pause.fill" : "play.fill",
                           label: track.isPlaying ? "Pause" : "Play") { music.send(.playPause) }
                IconButton(symbol: "forward.fill", label: "Next") { music.send(.next) }
            } else {
                Text("Nothing playing").font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
                Spacer()
            }
        }
    }
}

private struct TimerRow: View {
    let timer: CountdownTimer
    let presets: [Int]

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "timer").foregroundStyle(.orange).frame(width: 40)
            switch timer.phase {
            case .idle:
                Text("Timer").font(.system(size: 13, weight: .medium))
                Spacer()
                ForEach(presets.indices, id: \.self) { index in
                    let minutes = presets[index]
                    Button { timer.start(minutes: minutes) } label: {
                        Text("\(minutes)m")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 42, height: 26)
                            .background(.white.opacity(0.14), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start \(minutes) minute timer")
                }
            case .running, .paused:
                Text(timer.label).font(.system(size: 20, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.orange)
                Spacer()
                IconButton(symbol: timer.phase == .running ? "pause.fill" : "play.fill",
                           label: timer.phase == .running ? "Pause timer" : "Resume timer") { timer.togglePause() }
                IconButton(symbol: "xmark", label: "Cancel timer") { timer.cancel() }
            case .finished:
                Text("Time’s up").font(.system(size: 13, weight: .semibold)).foregroundStyle(.orange)
                Spacer()
                IconButton(symbol: "checkmark", label: "Dismiss") { timer.cancel() }
            }
        }
        .frame(height: 28)
    }
}

private struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
