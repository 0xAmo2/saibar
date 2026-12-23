import AppKit
import SwiftUI

/// An agent's lettered badge.
struct AgentBadge: View {
    let agent: AgentKind
    var size: CGFloat = 20

    var body: some View {
        if let logo = AgentLogo.image(for: agent) {
            Image(nsImage: logo)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityLabel(agent.name)
        } else {
            letters
        }
    }

    /// When the agent's app isn't installed, such as Claude Code on its own.
    private var letters: some View {
        let colors = agent.colors
        return Text(agent.badge)
            .font(.system(size: size * (agent.badge.count > 1 ? 0.42 : 0.5), weight: .heavy))
            .kerning(-0.3)
            .foregroundStyle(Color(red: colors.ink[0], green: colors.ink[1], blue: colors.ink[2]))
            .frame(width: size, height: size)
            .background(Color(red: colors.background[0], green: colors.background[1], blue: colors.background[2]),
                        in: RoundedRectangle(cornerRadius: size * 0.28))
            .accessibilityLabel(agent.name)
    }
}

/// Each agent's own logo, read from its app on this Mac rather than shipped
/// with Saibar. The app's icon file is used, not the Dock icon, so it keeps
/// its real colors when the Mac tints app icons.
@MainActor
enum AgentLogo {
    private static var cache: [AgentKind: NSImage?] = [:]

    static func image(for agent: AgentKind) -> NSImage? {
        if let cached = cache[agent] { return cached }
        let image = load(agent)
        cache[agent] = image
        return image
    }

    private static func load(_ agent: AgentKind) -> NSImage? {
        let workspace = NSWorkspace.shared
        func app(_ ids: [String]) -> URL? { ids.lazy.compactMap { workspace.urlForApplication(withBundleIdentifier: $0) }.first }
        switch agent {
        case .claude:
            return app(["com.anthropic.claudefordesktop"]).flatMap(iconFile)
        case .codex:
            // The ChatGPT app carries the Codex logo next to its own.
            guard let url = app(["com.openai.codex", "com.openai.chat"]) else { return nil }
            let logo = url.appending(path: "Contents/Resources/icon-codex-dark-color.png")
            return NSImage(contentsOf: logo) ?? iconFile(of: url)
        case .antigravity:
            return app(["com.google.antigravity"]).flatMap(iconFile)
        }
    }

    /// The icon named in the app's Info.plist, as the app ships it.
    private static func iconFile(of app: URL) -> NSImage? {
        guard let name = Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleIconFile") as? String else { return nil }
        let file = app.appending(path: "Contents/Resources").appending(path: name.hasSuffix(".icns") ? name : name + ".icns")
        return NSImage(contentsOf: file)
    }
}

/// The apps agents run in: their names, and bringing them to the front.
@MainActor
enum AgentApps {
    private static var names: [String: String] = [:]

    /// "Terminal", "ChatGPT", "Antigravity": the app's own name.
    static func name(of bundle: String) -> String? {
        if let name = names[bundle] { return name }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return nil }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        names[bundle] = name
        return name
    }

    /// Opens the app as a click on its Dock icon does: it comes in front of
    /// the app you're in, and a minimized window comes back.
    static func bringForward(_ bundle: String) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
        guard let url = running?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return }
        // Saibar is never the active app, so it hands its turn over first.
        if let running { NSApp.yieldActivation(to: running) }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { app, _ in
            // An app that ignores the reopen still comes to the front.
            Task { @MainActor in
                if let app = app ?? running, !app.isActive { app.activate(options: [.activateAllWindows]) }
            }
        }
    }
}

extension LimitBar {
    init(_ usage: AgentMonitor.Usage) {
        self.init(title: usage.title, window: usage.window)
    }
}

/// Every conversation the agents are in, and each agent's limits.
struct IslandAgentsPage: View {
    let model: IslandModel

    var body: some View {
        let agents = model.agents
        let connected = model.watchedAgents
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Agents").font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(summary(connected: connected.count, sessions: agents.sessions.count))
                    .font(.system(size: 11)).foregroundStyle(PlannerStyle.soft)
            }
            if agents.sessions.isEmpty {
                Text(connected.isEmpty ? "Connect Claude, Codex or Antigravity in Settings → AI Agents."
                                       : "No conversations right now. Dana is resting.")
                    .font(.system(size: 12)).foregroundStyle(PlannerStyle.faint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Whoever needs you first, then those at work.
                        ForEach(agents.sessions.sorted { rank($0) < rank($1) }) { SessionRow(session: $0) }
                    }
                }
                .scrollIndicators(.never)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.85), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            }
            if !connected.isEmpty {
                HStack(spacing: 6) {
                    ForEach(connected) { agent in LimitsCard(agent: agent, limits: agents.limits[agent]) }
                }
            }
        }
        .padding(.top, 2)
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

    private func summary(connected: Int, sessions: Int) -> String {
        let tools = "\(connected) tool\(connected == 1 ? "" : "s")"
        return sessions == 0 ? tools : "\(tools) · \(sessions) conversation\(sessions == 1 ? "" : "s")"
    }
}

private struct SessionRow: View {
    let session: AgentMonitor.Session

    var body: some View {
        HStack(spacing: 10) {
            AgentBadge(agent: session.agent)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(session.project).font(.system(size: 12.5)).lineLimit(1)
                if let app = session.app.flatMap(AgentApps.name(of:)) {
                    Text(app).font(.system(size: 10.5)).foregroundStyle(PlannerStyle.faint).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            state
            if let app = session.app {
                Button { AgentApps.bringForward(app) } label: {
                    Text("Go to").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(PlannerStyle.line))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Go to \(session.project)")
            }
        }
        .frame(height: 30)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1) }
    }

    private var state: some View {
        let (label, color): (String, Color) = switch session.state {
        case .working: ("Working", PlannerStyle.teal)
        case .waiting: ("Needs you", .orange)
        case .done: ("Done", .white.opacity(0.75))
        case .limited: ("At its limit", .red)
        case .idle: ("Idle", .white.opacity(0.5))
        }
        return HStack(spacing: 5) {
            if session.state == .working { Circle().fill(color).frame(width: 6, height: 6) }
            Text(label)
        }
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(color.opacity(0.14), in: Capsule())
    }
}

/// One agent's two limits, small.
private struct LimitsCard: View {
    let agent: AgentKind
    let limits: AgentMonitor.Limits?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                AgentBadge(agent: agent, size: 14)
                Text(agent.name).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
            }
            if let limits, !limits.isEmpty {
                HStack(spacing: 6) {
                    bar("5h", limits.fiveHour)
                    bar("wk", limits.sevenDay)
                }
            } else {
                Text(agent == .antigravity ? "Limits need its CLI" : "Limits not known yet")
                    .font(.system(size: 9.5)).foregroundStyle(PlannerStyle.faint).lineLimit(1)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
    }

    private func bar(_ title: String, _ window: AgentMonitor.Window?) -> some View {
        let used = window?.used ?? 0
        let color: Color = used >= 100 ? .red : used >= 80 ? .orange : .white
        return VStack(alignment: .leading, spacing: 1) {
            Text(window.map { "\(title) \(Int($0.used.rounded()))%" } ?? "\(title) –")
                .font(.system(size: 9).monospacedDigit()).foregroundStyle(used >= 80 ? color : .white.opacity(0.6))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(color).frame(width: proxy.size.width * min(1, used / 100))
                }
            }
            .frame(height: 3)
        }
        .help(window.map { "Resets \($0.resetDate.formatted(date: .abbreviated, time: .shortened))" } ?? "Not known yet")
    }
}
