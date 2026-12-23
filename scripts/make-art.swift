// Turns the drawings in art/ into Sources/Saibar/Art.swift, so the app needs
// no resource files. Run after changing a drawing: swift scripts/make-art.swift
import Foundation

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

func table(_ folder: String) throws -> String {
    let dir = root.appending(path: "art/\(folder)")
    let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "svg" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    let rows = try files.map { file in
        let svg = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        precondition(!svg.contains("\"###"), "\(file.lastPathComponent) can't be stored as a raw string")
        return "        \"\(file.deletingPathExtension().lastPathComponent)\": ###\"\(svg)\"###"
    }
    return "    static let \(folder): [String: String] = [\n\(rows.joined(separator: ",\n"))\n    ]"
}

let source = """
// Generated from the drawings in art/ by scripts/make-art.swift. Edit those, not this.
// swiftlint:disable all

enum Art {
\(try table("dana"))

\(try table("icons"))
}

"""
try source.write(to: root.appending(path: "Sources/Saibar/Art.swift"), atomically: true, encoding: .utf8)
print("Wrote Sources/Saibar/Art.swift")
