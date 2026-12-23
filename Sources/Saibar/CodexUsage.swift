import AppKit
import Foundation

/// Codex's usage limits, asked of Codex itself: its app server answers
/// `account/rateLimits/read` with the 5-hour and weekly windows. It's the
/// same request the ChatGPT app makes, using the account already signed in.
enum CodexUsage {
    /// Codex's own command, from the ChatGPT app or a separate install.
    static var tool: URL? {
        var places: [String] = []
        for id in ["com.openai.codex", "com.openai.chat"] {
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                places.append(app.appending(path: "Contents/Resources/codex-cli/bin/codex").path)
            }
        }
        places.append("/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex")
        places += ["/opt/homebrew/bin/codex", "/usr/local/bin/codex", URL.homeDirectory.appending(path: ".local/bin/codex").path]
        return places.first { FileManager.default.isExecutableFile(atPath: $0) }.map(URL.init(fileURLWithPath:))
    }

    /// Starts the app server, asks once, and stops it, within fifteen seconds.
    static func read(using tool: URL? = CodexUsage.tool) async -> AgentMonitor.Limits? {
        guard let tool else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = tool
                process.arguments = ["app-server"]
                let input = Pipe(), output = Pipe()
                process.standardInput = input
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return continuation.resume(returning: nil) }
                let messages = [
                    #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"saibar","version":"1"}}}"#,
                    #"{"jsonrpc":"2.0","method":"initialized"}"#,
                    #"{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read","params":{}}"#,
                ]
                input.fileHandleForWriting.write(Data((messages.joined(separator: "\n") + "\n").utf8))
                DispatchQueue.global().asyncAfter(deadline: .now() + 15) { if process.isRunning { process.terminate() } }
                var buffer = Data()
                var result: AgentMonitor.Limits?
                // Read line by line until the answer to request 2 arrives.
                while process.isRunning || !buffer.isEmpty {
                    let chunk = output.fileHandleForReading.availableData
                    if chunk.isEmpty { break }
                    buffer.append(chunk)
                    while let end = buffer.firstIndex(of: 10) {
                        let line = buffer[buffer.startIndex..<end]
                        buffer.removeSubrange(buffer.startIndex...end)
                        if let limits = parse(Data(line)) { result = limits }
                        if result != nil || isAnswer(Data(line)) { break }
                    }
                    if result != nil || buffer.isEmpty && !process.isRunning { break }
                }
                try? input.fileHandleForWriting.close()
                if process.isRunning { process.terminate() }
                continuation.resume(returning: result)
            }
        }
    }

    private static func isAnswer(_ line: Data) -> Bool {
        ((try? JSONSerialization.jsonObject(with: line)) as? [String: Any])?["id"] as? Int == 2
    }

    /// Reads `result.rateLimits.primary` and `.secondary`: `usedPercent`,
    /// `windowDurationMins` and `resetsAt`.
    static func parse(_ line: Data) -> AgentMonitor.Limits? {
        guard let message = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              message["id"] as? Int == 2,
              let limits = ((message["result"] as? [String: Any])?["rateLimits"]) as? [String: Any] else { return nil }
        var result = AgentMonitor.Limits()
        for key in ["primary", "secondary"] {
            guard let window = limits[key] as? [String: Any],
                  let used = (window["usedPercent"] as? NSNumber)?.doubleValue,
                  let resets = (window["resetsAt"] as? NSNumber)?.doubleValue else { continue }
            let value = AgentMonitor.Window(used: used, resetsAt: resets)
            let minutes = (window["windowDurationMins"] as? NSNumber)?.doubleValue ?? (key == "primary" ? 300 : 10080)
            if minutes <= 600 { result.fiveHour = value } else { result.sevenDay = value }
        }
        return result.isEmpty ? nil : result
    }
}
