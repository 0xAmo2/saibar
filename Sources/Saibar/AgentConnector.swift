import AppKit
import Foundation

/// An AI agent Saibar can watch.
enum AgentKind: String, CaseIterable, Identifiable, Codable {
    case claude, codex, antigravity

    var id: Self { self }

    var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        }
    }

    var fullName: String { self == .claude ? "Claude Code" : name }

    /// Letters on its badge: simple marks, not the makers' logos.
    var badge: String {
        switch self {
        case .claude: "C"
        case .codex: "Cx"
        case .antigravity: "A"
        }
    }

    /// Badge background and letter colours, as red, green and blue.
    var colors: (background: [Double], ink: [Double]) {
        switch self {
        case .claude: ([0.85, 0.47, 0.34], [1, 1, 1])
        case .codex: ([0.93, 0.93, 0.93], [0.07, 0.07, 0.07])
        case .antigravity: ([0.42, 0.5, 1], [1, 1, 1])
        }
    }
}

/// Connects an agent by adding hooks, a documented feature of each tool,
/// to its settings. Everything else in those files is left alone, and the
/// first time a file is changed a copy is kept beside it.
struct AgentConnector {
    enum Failure: LocalizedError {
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .unreadable(let file): "\(file) couldn’t be read, so nothing was changed."
            }
        }
    }

    static let marker = "Saibar/agent-helper"
    /// Antigravity names each hook; this is ours.
    static let hookName = "saibar"

    let kind: AgentKind
    var home = URL.homeDirectory
    var helper = URL.applicationSupportDirectory.appending(path: marker)

    init(_ kind: AgentKind, home: URL = .homeDirectory, helper: URL = URL.applicationSupportDirectory.appending(path: marker)) {
        self.kind = kind
        self.home = home
        self.helper = helper
    }

    static var all: [AgentConnector] { AgentKind.allCases.map { AgentConnector($0) } }

    var settingsFile: URL {
        switch kind {
        case .claude: home.appending(path: ".claude/settings.json")
        case .codex: home.appending(path: ".codex/hooks.json")
        case .antigravity: home.appending(path: ".gemini/config/hooks.json")
        }
    }

    /// Events Saibar listens to, for each agent.
    private var events: [String] {
        switch kind {
        case .claude: ["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "StopFailure", "Interrupt", "SessionEnd"]
        case .codex: ["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "Interrupt", "SessionEnd"]
        case .antigravity: ["SessionStart", "PreInvocation", "PostToolUse", "Stop"]
        }
    }

    private var command: String {
        let path = "'" + helper.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return kind == .claude ? "\(path) event" : "\(path) event \(kind.rawValue)"
    }

    /// Whether the agent seems to be on this Mac.
    var isInstalled: Bool {
        let files = FileManager.default
        switch kind {
        case .claude: return files.fileExists(atPath: home.appending(path: ".claude").path)
        case .codex:
            return files.fileExists(atPath: home.appending(path: ".codex").path)
                || NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") != nil
                || NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.chat") != nil
        case .antigravity:
            return files.fileExists(atPath: home.appending(path: ".gemini/config").path)
                || files.fileExists(atPath: home.appending(path: ".gemini/antigravity").path)
        }
    }

    var isConnected: Bool {
        guard let settings = try? read() else { return false }
        if kind == .antigravity { return settings[Self.hookName] != nil }
        guard let hooks = settings["hooks"] as? [String: Any] else { return false }
        return hooks.values.contains { ($0 as? [[String: Any]] ?? []).contains(where: Self.isOurs) }
    }

    /// Claude only: false when another status line is in use, so limits aren't available.
    var readsLimits: Bool {
        kind != .claude || Self.isOurStatusLine((try? read())?["statusLine"])
    }

    func connect() throws {
        var settings = try read()
        try installHelper()
        switch kind {
        case .antigravity:
            var hook: [String: Any] = [:]
            for event in events {
                let handler: [String: Any] = ["type": "command", "command": command, "timeout": 10]
                // Tool events take matcher groups; the others take handlers directly.
                hook[event] = event == "PostToolUse" ? [["matcher": ".*", "hooks": [handler]]] : [handler]
            }
            settings[Self.hookName] = hook
        case .claude, .codex:
            var hooks = Self.removingOurs(from: settings["hooks"] as? [String: Any] ?? [:])
            for event in events {
                // Codex runs these two in the foreground, for at most 3 seconds;
                // Claude can't wait for Interrupt in the background either.
                let ending = event == "Interrupt" || (kind == .codex && event == "SessionEnd")
                var hook: [String: Any] = ["type": "command", "command": command, "timeout": ending && kind == .codex ? 3 : 10]
                if !ending { hook["async"] = true }
                hooks[event] = (hooks[event] as? [Any] ?? []) + [["hooks": [hook]]]
            }
            settings["hooks"] = hooks

            if kind == .claude && settings["statusLine"] == nil {
                settings["statusLine"] = ["type": "command", "command": "'\(helper.path.replacingOccurrences(of: "'", with: "'\\''"))' status"]
            }
        }
        try write(settings)
    }

    func disconnect() throws {
        var settings = try read()
        switch kind {
        case .antigravity:
            settings[Self.hookName] = nil
        case .claude, .codex:
            let hooks = Self.removingOurs(from: settings["hooks"] as? [String: Any] ?? [:])
            settings["hooks"] = hooks.isEmpty ? nil : hooks
            if Self.isOurStatusLine(settings["statusLine"]) { settings["statusLine"] = nil }
        }
        try write(settings)
        // The helper is shared: keep it while any agent still uses it.
        if !AgentKind.allCases.contains(where: { $0 != kind && AgentConnector($0, home: home, helper: helper).isConnected }) {
            try? FileManager.default.removeItem(at: helper)
        }
    }

    /// Rewrites Saibar's hooks after the app changes how they're set up.
    /// Nothing is written when they're already current.
    static func updateHooks() {
        for connector in all where connector.isConnected { try? connector.connect() }
    }

    /// Brings an installed helper up to date after the app changes.
    static func updateHelper() {
        guard all.contains(where: \.isConnected), let first = all.first else { return }
        guard (try? Data(contentsOf: first.helper)) != Data(script.utf8) else { return }
        try? first.installHelper()
    }

    private static func isOurs(_ group: [String: Any]) -> Bool {
        (group["hooks"] as? [[String: Any]] ?? []).contains { ($0["command"] as? String)?.contains(marker) == true }
    }

    private static func isOurStatusLine(_ value: Any?) -> Bool {
        ((value as? [String: Any])?["command"] as? String)?.contains(marker) == true
    }

    private static func removingOurs(from hooks: [String: Any]) -> [String: Any] {
        hooks.compactMapValues { value in
            guard let groups = value as? [[String: Any]] else { return value }
            let kept = groups.filter { !isOurs($0) }
            return kept.isEmpty && !groups.isEmpty ? nil : kept
        }
    }

    private func read() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsFile.path) else { return [:] }
        guard let settings = try? JSONSerialization.jsonObject(with: Data(contentsOf: settingsFile)) as? [String: Any] else {
            throw Failure.unreadable(settingsFile.path.replacingOccurrences(of: home.path, with: "~"))
        }
        return settings
    }

    private func write(_ settings: [String: Any]) throws {
        let files = FileManager.default
        let target = settingsFile.resolvingSymlinksInPath()
        // A hooks file Saibar created and emptied is removed, not left behind.
        if kind != .claude && settings.isEmpty {
            if !files.fileExists(atPath: target.appendingPathExtension("before-saibar").path) { try? files.removeItem(at: target) }
            else { try Data("{}\n".utf8).write(to: target, options: .atomic) }
            return
        }
        try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        let backup = target.appendingPathExtension("before-saibar")
        // Keep the very first copy: the one from before this app touched it.
        if files.fileExists(atPath: target.path) && !files.fileExists(atPath: backup.path) {
            try files.copyItem(at: target, to: backup)
        }
        let data = try JSONSerialization.data(withJSONObject: settings,
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        // Unchanged: leave the file alone, so tools that check it aren't disturbed.
        if (try? Data(contentsOf: target)) == data { return }
        let mode = (try? files.attributesOfItem(atPath: target.path))?[.posixPermissions]
        try data.write(to: target, options: .atomic)
        if let mode { try? files.setAttributes([.posixPermissions: mode], ofItemAtPath: target.path) }
    }

    func installHelper() throws {
        try FileManager.default.createDirectory(at: helper.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Self.script.utf8).write(to: helper, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
    }

    /// Each agent passes details as JSON on standard input. The script keeps
    /// the few fields the island shows and drops the rest.
    static let script = #"""
    #!/usr/bin/osascript -l JavaScript
    // Installed by Saibar. Remove it with Settings > AI Agents > Disconnect.
    ObjC.import('Foundation');

    // What each event means, for each agent.
    const states = {
        claude: {
            SessionStart: 'idle', UserPromptSubmit: 'working', PostToolUse: 'working',
            PermissionRequest: 'waiting', Stop: 'done', StopFailure: 'idle', Interrupt: 'idle'
        },
        codex: {
            SessionStart: 'idle', UserPromptSubmit: 'working', PostToolUse: 'working',
            PermissionRequest: 'waiting', Stop: 'done', Interrupt: 'idle'
        },
        antigravity: { SessionStart: 'idle', PreInvocation: 'working', PostToolUse: 'working', Stop: 'done' }
    };

    function env(name) {
        return ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey(name));
    }

    function run(argv) {
        const agent = argv[1] || 'claude';
        // Codex and Antigravity read JSON back; an empty object changes nothing.
        const reply = agent === 'claude' ? '' : '{}';
        try {
            const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile;
            const input = JSON.parse(ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding)));
            const support = ObjC.unwrap($('~/Library/Application Support/Saibar/agents').stringByExpandingTildeInPath);
            const folder = env('SAIBAR_AGENTS') || support;
            $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(folder, true, $(), null);
            if (argv[0] === 'status') return status(input, folder);
            event(agent, input, folder);
        } catch (error) {}
        return reply;
    }

    function save(path, value) {
        $(JSON.stringify(value)).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
    }

    function event(agent, input, folder) {
        const table = states[agent];
        if (!table) return;
        const camel = agent === 'antigravity';
        const raw = String(camel ? input.conversationId : input.session_id);
        // Antigravity's subagents have their own conversation: follow the main one.
        if (camel && input.rootConversationId && input.rootConversationId !== input.conversationId) return;
        if (!/^[A-Za-z0-9_-]+$/.test(raw)) return;
        const id = agent === 'claude' ? raw : agent + '-' + raw;
        const path = folder + '/' + id + '.json';
        const name = camel ? input.hookEventName : input.hook_event_name;
        const now = Date.now() / 1000;
        if (name === 'SessionEnd') {
            $.NSFileManager.defaultManager.removeItemAtPathError(path, null);
            return;
        }
        let state = table[name];
        if (!state) return;
        if (name === 'StopFailure' && input.error === 'rate_limit') state = 'limited';
        if (camel && name === 'Stop') {
            if (input.continuationActive || input.fullyIdle === false) state = 'working';
            else if (input.terminationReason === 'USER_CANCELED' || input.terminationReason === 'ERROR') state = 'idle';
        }
        if (name === 'PostToolUse') {
            // A subagent may outlive the main task, and background hooks can
            // arrive out of order: neither should restart a finished task.
            if (input.agent_id) return;
            const old = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
            try {
                const last = JSON.parse(ObjC.unwrap(old));
                if (last.state === 'done' && now - last.updated < 2) return;
            } catch (error) {}
        }
        const places = camel ? (input.workspacePaths || []) : [];
        const root = (agent === 'claude' && env('CLAUDE_PROJECT_DIR')) || places[0] || input.cwd || '';
        const record = { id: id, agent: agent, project: root.split('/').filter(Boolean).pop() || '', state: state, updated: now };
        // The app it runs in, so Saibar can bring it to the front.
        const app = env('__CFBundleIdentifier');
        if (app) record.app = app;
        // Codex keeps its usage limits in the conversation's log.
        if (agent === 'codex' && input.transcript_path) record.transcript = String(input.transcript_path);
        save(path, record);
    }

    function status(input, folder) {
        const limits = input.rate_limits;
        if (!limits) return 'Saibar';
        const pick = w => w && w.used_percentage != null && w.resets_at ? { used: w.used_percentage, resetsAt: w.resets_at } : undefined;
        const five = pick(limits.five_hour), week = pick(limits.seven_day);
        if (!five && !week) return 'Saibar';
        save(folder + '/limits.json', { fiveHour: five, sevenDay: week });
        return 'Saibar · ' + [five && '5h ' + Math.round(five.used) + '%', week && 'week ' + Math.round(week.used) + '%'].filter(Boolean).join(' · ');
    }
    """#
}
