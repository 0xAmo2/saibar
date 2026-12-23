import AppKit
import Observation

/// Finds new versions of Saibar on the project's GitHub releases page, and
/// installs them. The project is named in Info.plist under SaibarRepository,
/// as "owner/name". Each release needs a tag like v0.2.0 and a .dmg with
/// Saibar.app inside, which `./build.sh dmg` makes.
@MainActor
@Observable
final class Updater {
    struct Release: Equatable {
        let version: String
        let notes: String
        let page: URL
        let download: URL?
        let size: Int
    }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case installing(String)
        case failed(String)
    }

    private(set) var state = State.idle
    private(set) var lastChecked: Date? { didSet { UserDefaults.standard.set(lastChecked, forKey: "lastUpdateCheck") } }
    /// Told when an automatic check finds something new.
    @ObservationIgnored var onFound: (Release) -> Void = { _ in }

    @ObservationIgnored private var timer: Timer?

    let repository: String
    let version: String

    var isConfigured: Bool { repository.contains("/") }
    var releasesPage: URL? { isConfigured ? URL(string: "https://github.com/\(repository)/releases") : nil }

    init(repository: String? = nil, version: String? = nil) {
        self.repository = (repository ?? Bundle.main.object(forInfoDictionaryKey: "SaibarRepository") as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        self.version = version ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        lastChecked = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date
    }

    /// Checks once a day while `enabled`.
    func schedule(enabled: Bool) {
        timer?.invalidate()
        timer = nil
        guard enabled, isConfigured else { return }
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        checkIfDue()
    }

    private func checkIfDue() {
        guard Date().timeIntervalSince(lastChecked ?? .distantPast) > 86400 else { return }
        Task { await check(quietly: true) }
    }

    func check(quietly: Bool = false) async {
        guard isConfigured, let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            state = .failed("This copy of Saibar doesn’t know where its project is.")
            return
        }
        if case .installing = state { return }
        state = .checking
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Saibar", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 404 {
                // No releases yet.
                lastChecked = Date()
                state = .upToDate
                return
            }
            guard code == 200 else { throw URLError(.badServerResponse) }
            let latest = try JSONDecoder().decode(GitHubRelease.self, from: data)
            lastChecked = Date()
            let version = latest.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            guard Self.isNewer(version, than: self.version) else {
                state = .upToDate
                return
            }
            let dmg = latest.assets.first { $0.name.lowercased().hasSuffix(".dmg") }
            let release = Release(version: version, notes: latest.body ?? "", page: latest.html_url,
                                  download: dmg?.browser_download_url, size: dmg?.size ?? 0)
            state = .available(release)
            if quietly { onFound(release) }
        } catch {
            state = quietly ? .idle : .failed("Couldn’t reach GitHub. Check your internet connection.")
        }
    }

    /// Downloads the release, swaps it in for this copy of Saibar, and reopens.
    func install(_ release: Release) async {
        guard let download = release.download else {
            NSWorkspace.shared.open(release.page)
            return
        }
        let app = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
            state = .failed("Saibar can’t replace itself in this folder. Download it from the releases page instead.")
            return
        }
        do {
            state = .installing("Downloading Saibar \(release.version)…")
            let (file, _) = try await URLSession.shared.download(from: download)
            let work = FileManager.default.temporaryDirectory.appending(path: "saibar-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let dmg = work.appending(path: "Saibar.dmg")
            try FileManager.default.moveItem(at: file, to: dmg)

            state = .installing("Opening the download…")
            let staged = try await Self.unpack(dmg, into: work, identifier: Bundle.main.bundleIdentifier ?? "", newerThan: version)

            state = .installing("Restarting Saibar…")
            try Self.swap(app, with: staged, after: ProcessInfo.processInfo.processIdentifier, cleaning: work)
            NSApp.terminate(nil)
        } catch {
            state = .failed(error is UpdateError ? "The download wasn’t a newer Saibar, so nothing was changed."
                                                 : "The update couldn’t be installed: \(error.localizedDescription)")
        }
    }

    /// Copies Saibar.app out of a downloaded disk image, after checking it is
    /// Saibar (same identifier) and newer than `version`.
    nonisolated static func unpack(_ dmg: URL, into work: URL, identifier: String, newerThan version: String) async throws -> URL {
        let mount = work.appending(path: "mount")
        try await run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-mountpoint", mount.path])
        let staged = work.appending(path: "Saibar.app")
        let copied = Result { try FileManager.default.copyItem(at: mount.appending(path: "Saibar.app"), to: staged) }
        try? await run("/usr/bin/hdiutil", ["detach", mount.path, "-quiet"])
        try copied.get()
        // Only ever install Saibar itself.
        let info = Bundle(url: staged)
        guard info?.bundleIdentifier == identifier,
              let newVersion = info?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              isNewer(newVersion, than: version) else {
            throw UpdateError.wrongApp
        }
        return staged
    }

    /// Starts a small script that waits for process `pid` to quit, puts
    /// `staged` in place of `app`, opens it, and removes `work`.
    nonisolated static func swap(_ app: URL, with staged: URL, after pid: Int32, cleaning work: URL, open: Bool = true) throws {
        let script = """
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        rm -rf "$1" && /usr/bin/ditto "$2" "$1" && /usr/bin/xattr -dr com.apple.quarantine "$1"
        \(open ? "open \"$1\"" : "")
        rm -rf "$3"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "saibar-update", app.path, staged.path, work.path]
        try process.run()
    }

    /// Compares versions like 0.10.2 and 0.9, number by number.
    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ version: String) -> [Int] { version.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        let a = parts(candidate), b = parts(current)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0, y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }

    enum UpdateError: Error { case wrongApp, failed(String) }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 { done.resume() } else { done.resume(throwing: UpdateError.failed(tool)) }
            }
            do { try process.run() } catch { done.resume(throwing: error) }
        }
    }
}

/// The parts of GitHub's release format that Saibar reads.
private struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
        let size: Int
    }

    let tag_name: String
    let body: String?
    let html_url: URL
    let assets: [Asset]
}
