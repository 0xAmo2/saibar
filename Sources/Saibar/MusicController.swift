import AppKit
import Observation

/// Shows and controls whatever macOS considers "now playing": YouTube Music,
/// Spotify, Music, browser tabs and so on (the same source as Control Center).
///
/// That information lives in the private MediaRemote framework, which since
/// macOS 15.4 only answers Apple's own programs. `osascript` is one of them,
/// so a small script running inside it does the reading and sends commands.
/// Being private, this can break in a future macOS update.
@MainActor
@Observable
final class MusicController {
    struct NowPlaying: Equatable, Decodable {
        var app: String
        var bundleID: String
        var title: String
        var artist: String
        var isPlaying: Bool
        /// The size of the cover the app gave macOS; 0 when it gave none.
        var coverSize: Int = 0
        /// The cover itself, in base 64, sent only when it changes.
        var cover: String?

        enum CodingKeys: String, CodingKey { case app, bundleID, title, artist, isPlaying, coverSize, cover }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            app = try c.decode(String.self, forKey: .app)
            bundleID = try c.decode(String.self, forKey: .bundleID)
            title = try c.decode(String.self, forKey: .title)
            artist = try c.decode(String.self, forKey: .artist)
            isPlaying = try c.decode(Bool.self, forKey: .isPlaying)
            coverSize = try c.decodeIfPresent(Int.self, forKey: .coverSize) ?? 0
            cover = try c.decodeIfPresent(String.self, forKey: .cover)
        }

        init(app: String, bundleID: String, title: String, artist: String, isPlaying: Bool, coverSize: Int = 0, cover: String? = nil) {
            self.app = app; self.bundleID = bundleID; self.title = title; self.artist = artist
            self.isPlaying = isPlaying; self.coverSize = coverSize; self.cover = cover
        }
    }

    /// Raw values are MediaRemote command numbers.
    enum Command: Int {
        case playPause = 2, next = 4, previous = 5
    }

    private(set) var nowPlaying: NowPlaying? {
        didSet { updateArtwork(previous: oldValue) }
    }
    private(set) var artwork: NSImage?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var buffer = Data()
    @ObservationIgnored private var watcher: Process?

    @ObservationIgnored var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled { startWatching() } else { stopWatching() }
        }
    }
    @ObservationIgnored var findsArtwork = false {
        didSet { if findsArtwork != oldValue { loadArtwork() } }
    }

    func send(_ command: Command) {
        let process = Self.makeProcess(script: """
        ObjC.import('Foundation');
        $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework').load;
        ObjC.bindFunction('MRMediaRemoteSendCommand', ['bool', ['int', 'id']]);
        $.MRMediaRemoteSendCommand(\(command.rawValue), $());
        // Delivery is asynchronous: exiting right away would drop the command.
        $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.5));
        """)
        process.standardOutput = FileHandle.nullDevice
        try? process.run()
    }

    /// Shows this track instead of what's playing, for previews and tests.
    func use(_ track: NowPlaying?) {
        stopWatching()
        nowPlaying = track
    }

    private func updateArtwork(previous: NowPlaying?) {
        let track = nowPlaying
        // The app's own cover: Spotify, Music, Anghami and most others give one.
        if let cover = track?.cover, let data = Data(base64Encoded: cover), let image = NSImage(data: data) {
            artworkTask?.cancel()
            artwork = image
            return
        }
        let isSameTrack = track?.title == previous?.title && track?.artist == previous?.artist
            && track?.bundleID == previous?.bundleID
        if !isSameTrack { loadArtwork() }
    }

    /// Looks a cover up online, for players that give macOS none, such as
    /// Chrome and some web players.
    private func loadArtwork() {
        // The app gave a cover, which is already showing.
        if let track = nowPlaying, track.coverSize > 0, artwork != nil { return }
        artworkTask?.cancel()
        artwork = nil
        guard findsArtwork, let track = nowPlaying, track.coverSize == 0 else { return }
        artworkTask = Task { [weak self] in
            // The short wait avoids a lookup for every song skipped past;
            // the longer ones retry when the network is down.
            for delay in [0.5, 5, 30] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                do {
                    let image = try await YouTubeArtwork.find(title: track.title, artist: track.artist)
                    // A cover from the app, arrived meanwhile, wins.
                    guard !Task.isCancelled, self?.nowPlaying?.coverSize == 0 else { return }
                    self?.artwork = image
                    return
                } catch { continue }
            }
        }
    }

    /// Starts the script that prints one JSON line whenever playback changes.
    private func startWatching() {
        guard isEnabled, watcher == nil else { return }
        let process = Self.makeProcess(script: Self.watchScript)
        let pipe = Pipe()
        process.standardOutput = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil } // script ended
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // Ignore output from a watcher that was already replaced.
                    guard let self, self.watcher === process else { return }
                    if data.isEmpty { self.restartWatching() } else { self.receive(data) }
                }
            }
        }
        do {
            try process.run()
            watcher = process
        } catch { NSLog("Could not watch now playing: \(error)") }
    }

    private func stopWatching() {
        watcher?.terminate()
        watcher = nil
        buffer.removeAll()
        nowPlaying = nil
    }

    private func restartWatching() {
        stopWatching()
        Task {
            try? await Task.sleep(for: .seconds(5))
            startWatching()
        }
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = Data(buffer[buffer.startIndex..<end])
            buffer = Data(buffer[buffer.index(after: end)...])
            // "null" means nothing is playing and decodes to nil.
            nowPlaying = (try? JSONDecoder().decode(NowPlaying?.self, from: line)) ?? nil
        }
    }

    private static func makeProcess(script: String) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script]
        process.standardError = FileHandle.nullDevice
        return process
    }

    private static let watchScript = """
    ObjC.import('Foundation');
    ObjC.bindFunction('getppid', ['int', []]);
    $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework').load;
    const Request = $.NSClassFromString('MRNowPlayingRequest');
    const output = $.NSFileHandle.fileHandleWithStandardOutput;
    const parent = $.getppid();

    function read() {
        try {
            const info = Request.localNowPlayingItem.nowPlayingInfo;
            const get = key => ObjC.unwrap(info.valueForKey('kMRMediaRemoteNowPlayingInfo' + key));
            const title = get('Title');
            if (!title) return null;
            return {
                app: ObjC.unwrap(Request.localNowPlayingPlayerPath.client.displayName) || '',
                bundleID: ObjC.unwrap(Request.localNowPlayingPlayerPath.client.bundleIdentifier) || '',
                title: title,
                artist: get('Artist') || '',
                isPlaying: Boolean(Request.localIsPlaying),
                coverSize: 0,
                data: info.valueForKey('kMRMediaRemoteNowPlayingInfoArtworkData')
            };
        } catch (error) { return null; }
    }

    let last = '';
    let lastCover = '';
    // Stop when the app that started this script is gone.
    while ($.getppid() === parent) {
        const item = read();
        let data = null;
        if (item) {
            data = item.data;
            delete item.data;
            item.coverSize = (data && !data.isNil()) ? Number(data.length) : 0;
        }
        const line = JSON.stringify(item);
        if (line !== last) {
            last = line;
            // The cover goes along only when it changes: it's large.
            const coverKey = item ? item.title + '|' + item.artist + '|' + item.coverSize : '';
            if (item && item.coverSize > 0 && coverKey !== lastCover) {
                item.cover = ObjC.unwrap(data.base64EncodedStringWithOptions(0));
            }
            lastCover = coverKey;
            output.writeData($(JSON.stringify(item) + '\\n').dataUsingEncoding($.NSUTF8StringEncoding));
        }
        $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(1));
    }
    """
}
