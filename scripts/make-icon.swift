// Draws the app icon, the menu bar icon and PNG copies of the logos from the
// SVG files in brand/. Run from the project folder:
//   swift scripts/make-icon.swift
import AppKit

func draw(_ svg: String, width: Int, to path: String) throws {
    guard let image = NSImage(contentsOfFile: svg) else { fatalError("Can't read \(svg)") }
    let height = Int((Double(width) * image.size.height / image.size.width).rounded())
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try draw("brand/icon.svg", width: points * scale, to: iconset.appendingPathComponent(name).path)
    }
}
try draw("brand/menu-bar.svg", width: 18, to: "Resources/MenuBarIcon.png")
try draw("brand/menu-bar.svg", width: 36, to: "Resources/MenuBarIcon@2x.png")
try draw("brand/icon.svg", width: 1024, to: "brand/png/icon-1024.png")
for name in ["logo-light", "logo-dark", "wordmark-light", "wordmark-dark"] {
    try draw("brand/\(name).svg", width: 1600, to: "brand/png/\(name).png")
}

let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
