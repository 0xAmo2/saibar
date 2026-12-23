import AppKit

/// Finds the cover of a song whose player gives macOS none, such as Chrome.
///
/// macOS doesn't give other apps the artwork itself, so this looks the song up
/// by title and artist in YouTube Music's own search. That is the service the
/// website uses, not a documented API, so it may change without notice.
enum YouTubeArtwork {
    struct Result: Equatable {
        var title: String
        var subtitle: String
        var imageURL: URL
        var isSquare: Bool // album cover, as opposed to a video thumbnail
    }

    /// Returns nil when no result matches; throws when YouTube can't be reached.
    static func find(title: String, artist: String) async throws -> NSImage? {
        for guess in guesses(title: title, artist: artist) {
            if let image = try await search(title: guess.title, artist: guess.artist) { return image }
        }
        return nil
    }

    /// What the song might be called. Web players like SoundCloud give the
    /// uploading account as the artist and often put the singer in the title,
    /// as in "Singer - Song (Official Audio)".
    static func guesses(title: String, artist: String) -> [(title: String, artist: String)] {
        var list = [(title: title, artist: artist)]
        let cleaned = withoutLabels(title)
        for separator in [" - ", " – ", " — ", " | "] {
            let parts = cleaned.components(separatedBy: separator)
            guard parts.count == 2 else { continue }
            let singer = parts[0].trimmingCharacters(in: .whitespaces), song = parts[1].trimmingCharacters(in: .whitespaces)
            if !singer.isEmpty && !song.isEmpty { list.append((song, singer)) }
            break
        }
        if cleaned != title && list.count == 1 { list.append((cleaned, artist)) }
        return list
    }

    /// Drops bracketed labels that aren't part of the song's name, such as
    /// "(Official Audio)" or "[Free Download]". A remix keeps its label, so it
    /// never gets the original's cover.
    static func withoutLabels(_ title: String) -> String {
        let labels = ["official", "audio", "video", "lyric", "free download", "download", "prod", "hq", "hd", "visualizer", "music video", "كلمات", "حصريا", "فيديو"]
        var result = title
        while let range = result.range(of: #"\s*[\(\[][^\(\)\[\]]*[\)\]]"#, options: [.regularExpression, .backwards]) {
            let inside = result[range].lowercased()
            guard labels.contains(where: { inside.contains($0) }), !inside.contains("remix") else { break }
            result.removeSubrange(range)
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    private static func search(title: String, artist: String) async throws -> NSImage? {
        var request = URLRequest(url: URL(string: "https://music.youtube.com/youtubei/v1/search?prettyPrint=false")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            // In English, YouTube names Arabic songs in Latin letters
            // ("Tamally Maak"), so they'd never match: ask in Arabic instead.
            "context": ["client": ["clientName": "WEB_REMIX", "clientVersion": "1.20250101.01.00", "hl": language(of: title + artist)]],
            "query": "\(title) \(artist)"
        ])
        let json = try JSONSerialization.jsonObject(with: try await load(request))
        guard let match = bestMatch(title: title, artist: artist, in: results(in: json)) else { return nil }
        return NSImage(data: try await load(URLRequest(url: match.imageURL)))
    }

    /// Requires the same title and artist, so a wrong cover is never shown.
    static func bestMatch(title: String, artist: String, in results: [Result]) -> Result? {
        let title = plain(title), artist = plain(artist)
        let matches = results.filter {
            plain($0.title) == title && (artist.isEmpty || plain($0.subtitle).contains(artist))
        }
        return matches.first(where: \.isSquare) ?? matches.first
    }

    /// "ar" when the song is named in Arabic letters, otherwise "en".
    static func language(of text: String) -> String {
        text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) || (0x0750...0x077F).contains($0.value) } ? "ar" : "en"
    }

    /// Text reduced to what matters for a match: no case, accents or vowel
    /// marks, and one form for the Arabic letters written several ways.
    static func plain(_ text: String) -> String {
        var result = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        for (from, to) in [("أ", "ا"), ("إ", "ا"), ("آ", "ا"), ("ٱ", "ا"), ("ة", "ه"), ("ى", "ي"), ("ؤ", "و"), ("ئ", "ي"), ("ـ", "")] {
            result = result.replacingOccurrences(of: from, with: to)
        }
        // Vowel marks (harakat), in case folding left any.
        result.unicodeScalars.removeAll { (0x064B...0x065F).contains($0.value) || $0.value == 0x0670 }
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// Collects every song and video entry, wherever it sits in the response.
    static func results(in json: Any) -> [Result] {
        if let list = json as? [Any] { return list.flatMap(results(in:)) }
        guard let object = json as? [String: Any] else { return [] }
        return object.flatMap { key, value -> [Result] in
            var found = results(in: value)
            if key == "musicCardShelfRenderer" || key == "musicResponsiveListItemRenderer",
               let item = value as? [String: Any], let result = result(from: item) {
                found.insert(result, at: 0)
            }
            return found
        }
    }

    private static func result(from item: [String: Any]) -> Result? {
        var texts = [text(item["title"]), text(item["subtitle"])]
        if let columns = item["flexColumns"] as? [[String: Any]] {
            texts = columns.map {
                text(($0["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"])
            }
        }
        let holder = (item["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any]
        let images = (holder?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        guard texts.count >= 2, !texts[0].isEmpty,
              let image = images?.last,
              let address = image["url"] as? String,
              let url = URL(string: address), url.scheme == "https" else { return nil }
        return Result(title: texts[0], subtitle: texts[1], imageURL: url,
                      isSquare: image["width"] as? Int == image["height"] as? Int)
    }

    private static func text(_ value: Any?) -> String {
        let runs = (value as? [String: Any])?["runs"] as? [[String: Any]] ?? []
        return runs.compactMap { $0["text"] as? String }.joined()
    }

    private static func load(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
