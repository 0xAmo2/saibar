import Foundation

/// Antigravity's usage limits, from its command-line tool when it's installed:
/// `agy usage --json` prints each quota with how much is left and when it resets.
enum AntigravityUsage {
    static let places = ["/opt/homebrew/bin/agy", "/usr/local/bin/agy",
                         URL.homeDirectory.appending(path: ".local/bin/agy").path,
                         URL.homeDirectory.appending(path: ".antigravity/bin/agy").path]

    static var tool: URL? {
        places.first { FileManager.default.isExecutableFile(atPath: $0) }.map(URL.init(fileURLWithPath:))
    }

    /// Runs the tool, giving up after ten seconds.
    static func read() async -> AgentMonitor.Limits? {
        guard let tool else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = tool
                process.arguments = ["usage", "--json"]
                let output = Pipe()
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return continuation.resume(returning: nil) }
                DispatchQueue.global().asyncAfter(deadline: .now() + 10) { if process.isRunning { process.terminate() } }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: parse(data))
            }
        }
    }

    /// The format isn't documented, so this looks for any quota that names
    /// its window (five hours or a week), with a share left or used and a reset.
    static func parse(_ data: Data, now: Date = Date()) -> AgentMonitor.Limits? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        var limits = AgentMonitor.Limits()
        func visit(_ value: Any, label: String) {
            if let array = value as? [Any] {
                array.forEach { visit($0, label: label) }
                return
            }
            guard let item = value as? [String: Any] else { return }
            let text = (label + " " + item.compactMap { key, value in value is String ? "\(key) \(value)" : key }.joined(separator: " ")).lowercased()
            if let used = usedPercent(item), let reset = resetDate(item, now: now) {
                let window = AgentMonitor.Window(used: used, resetsAt: reset.timeIntervalSince1970)
                // The tightest of each kind counts: model groups share the same windows.
                if text.contains("week") || text.contains("7d") || text.contains("7 day") {
                    if (limits.sevenDay?.used ?? -1) < used { limits.sevenDay = window }
                } else if text.contains("5h") || text.contains("5-hour") || text.contains("five") || text.contains("5 hour") || text.contains("hour")
                            // Unnamed: a reset within five hours means the short window.
                            || (isQuota(item) && reset.timeIntervalSince(now) <= 5 * 3600) {
                    if (limits.fiveHour?.used ?? -1) < used { limits.fiveHour = window }
                } else if isQuota(item) {
                    if (limits.sevenDay?.used ?? -1) < used { limits.sevenDay = window }
                }
            }
            for (key, value) in item where value is [String: Any] || value is [Any] { visit(value, label: label + " " + key) }
        }
        visit(object, label: "")
        return limits.isEmpty ? nil : limits
    }

    /// A bucket as Antigravity documents it: a share left and a reset.
    private static func isQuota(_ item: [String: Any]) -> Bool {
        (item["remaining_fraction"] ?? item["remainingFraction"]) != nil
            && (item["reset_time"] ?? item["resetTime"] ?? item["reset_in_seconds"] ?? item["resetInSeconds"]) != nil
    }

    private static func usedPercent(_ item: [String: Any]) -> Double? {
        func number(_ key: String) -> Double? {
            (item[key] as? NSNumber)?.doubleValue ?? (item[key] as? String).flatMap { Double($0.replacingOccurrences(of: "%", with: "")) }
        }
        if let fraction = number("remaining_fraction") ?? number("remainingFraction") { return (1 - fraction) * 100 }
        if let left = number("remaining_percent") ?? number("remainingPercent") ?? number("percent_left") ?? number("percentLeft") { return 100 - left }
        if let used = number("used_percent") ?? number("usedPercent") ?? number("used_percentage") { return used }
        return nil
    }

    private static func resetDate(_ item: [String: Any], now: Date) -> Date? {
        for key in ["reset_in_seconds", "resetInSeconds", "resets_in_seconds"] {
            if let seconds = (item[key] as? NSNumber)?.doubleValue { return now.addingTimeInterval(seconds) }
        }
        for key in ["reset_time", "resetTime", "resets_at", "resetsAt", "reset_at"] {
            if let seconds = (item[key] as? NSNumber)?.doubleValue { return Date(timeIntervalSince1970: seconds > 1e12 ? seconds / 1000 : seconds) }
            if let text = item[key] as? String, let date = try? Date(text, strategy: .iso8601) { return date }
        }
        return nil
    }
}
