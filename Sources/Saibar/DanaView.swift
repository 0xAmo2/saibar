import SwiftUI

/// Dana, the pearl pet, named after the Gulf word for a large, precious pearl.
/// Her face shows what the agents are doing. Her shine and shell show how much
/// of the limit is left. Drawn on a 224 × 224 grid, like the design sketches.
struct DanaView: View {
    let activity: AgentMonitor.Activity
    let supply: AgentMonitor.Supply
    let size: CGFloat
    /// Her shell, what she wears, and her rank's glow.
    var look = DanaLook.plain
    /// Bubbles, stars and the like around her mood.
    var extras = true

    /// The drawn layers of what she wears, looked up once per update.
    private struct Layers {
        var back: [Image] = [], crest: [Image] = [], face: [Image] = [], front: [Image] = []
    }

    /// Drawn once, without moving: for the many small pictures in the shop.
    var still = false

    var body: some View {
        let layers = Self.layers(for: look)
        Group {
            if still {
                // A moment with her eyes open.
                canvas(layers, time: 1)
            } else {
                // A sleeping pearl barely moves, so she can be drawn less often.
                TimelineView(.animation(minimumInterval: activity == .sleeping ? 1 / 6 : 1 / 15)) { timeline in
                    canvas(layers, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Dana the pearl")
    }

    private static let ink = Color(red: 0.17, green: 0.13, blue: 0.2)

    /// A shell's colours: inside top and bottom, inside ribs, outside top and
    /// bottom (also the edge), outside ribs.
    private struct Palette {
        let nacre: Gradient, innerRib: Color, shell: Gradient, edge: Color, rib: Color

        init(_ hex: [UInt32]) {
            func color(_ value: UInt32) -> Color {
                Color(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
            }
            nacre = Gradient(colors: [color(hex[0]), color(hex[1])])
            innerRib = color(hex[2])
            shell = Gradient(colors: [color(hex[3]), color(hex[4])])
            edge = color(hex[4])
            rib = color(hex[5])
        }
    }

    private static let palettes: [DanaLook.Shell: Palette] = [
        .classic: Palette([0xFFD9CF, 0xE8A8B5, 0xD38C9C, 0xBA8A6B, 0x7D5646, 0x5F3D31]),
        .coral: Palette([0xFFD3D3, 0xF28B95, 0xE0707D, 0xE0213A, 0xA50D20, 0x7D0A18]),
        .night: Palette([0xDFE6FB, 0x9FB2E8, 0x8197D6, 0x30497F, 0x14244A, 0x0D1834]),
        .gold: Palette([0xFFF3CF, 0xF6D27A, 0xE5B94E, 0xE2B04A, 0x9B6D17, 0x7A5410])
    ]

    /// Worn things may reach a little past her square, so the canvas is larger.
    private func canvas(_ layers: Layers, time: Double) -> some View {
        Canvas { context, _ in
            context.scaleBy(x: size / 224, y: size / 224)
            context.translateBy(x: 12 + Self.bleed, y: 20 + Self.bleed)
            draw(in: &context, layers: layers, time: time)
        }
        .frame(width: size * (1 + 2 * Self.bleed / 224), height: size * (1 + 2 * Self.bleed / 224))
    }

    private var palette: Palette { Self.palettes[look.shell] ?? Self.palettes[.classic]! }

    /// How far, in grid units, worn things may reach outside her square.
    private static let bleed: CGFloat = 24

    /// The drawings cover this part of her grid.
    private static let artFrame = CGRect(x: -26, y: -24, width: 252, height: 240)

    @MainActor
    private static func layers(for look: DanaLook) -> Layers {
        func images(_ part: String) -> [Image] {
            look.layers.compactMap { ArtImage.dana("\($0)-\(part)").map { Image(nsImage: $0) } }
        }
        return Layers(back: images("back"), crest: images("crest"), face: images("face"), front: images("front"))
    }
    private static let pearl = Gradient(colors: [.white, Color(red: 0.98, green: 0.93, blue: 0.94), Color(red: 0.85, green: 0.76, blue: 0.86)])
    private static let dullPearl = Gradient(colors: [Color(white: 0.89), Color(red: 0.6, green: 0.61, blue: 0.67)])

    private static let fan = Path { p in
        p.move(to: .init(x: 24, y: 134))
        p.addCurve(to: .init(x: 46, y: 58), control1: .init(x: 16, y: 92), control2: .init(x: 30, y: 66))
        p.addCurve(to: .init(x: 82, y: 34), control1: .init(x: 50, y: 40), control2: .init(x: 70, y: 30))
        p.addCurve(to: .init(x: 118, y: 34), control1: .init(x: 92, y: 22), control2: .init(x: 108, y: 22))
        p.addCurve(to: .init(x: 154, y: 58), control1: .init(x: 130, y: 30), control2: .init(x: 150, y: 40))
        p.addCurve(to: .init(x: 176, y: 134), control1: .init(x: 170, y: 66), control2: .init(x: 184, y: 92))
        p.closeSubpath()
    }
    private static let fanRibs = Path { p in
        for x in [-52.0, -27, 0, 27, 52] {
            p.move(to: .init(x: 100, y: 138))
            p.addQuadCurve(to: .init(x: 100 + x * 1.12, y: 36 + abs(x) * 0.42), control: .init(x: 100 + x * 0.8, y: 90))
        }
    }
    private static let bowl = Path { p in
        p.move(to: .init(x: 20, y: 134))
        p.addQuadCurve(to: .init(x: 100, y: 148), control: .init(x: 60, y: 150))
        p.addQuadCurve(to: .init(x: 180, y: 134), control: .init(x: 140, y: 150))
        p.addCurve(to: .init(x: 100, y: 188), control1: .init(x: 176, y: 170), control2: .init(x: 140, y: 188))
        p.addCurve(to: .init(x: 20, y: 134), control1: .init(x: 60, y: 188), control2: .init(x: 24, y: 170))
        p.closeSubpath()
    }
    private static let bowlRibs = Path { p in
        p.move(to: .init(x: 62, y: 150)); p.addQuadCurve(to: .init(x: 82, y: 182), control: .init(x: 68, y: 170))
        p.move(to: .init(x: 100, y: 150)); p.addLine(to: .init(x: 100, y: 184))
        p.move(to: .init(x: 138, y: 150)); p.addQuadCurve(to: .init(x: 118, y: 182), control: .init(x: 132, y: 170))
    }

    private func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }

    private func line(_ width: Double) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

    private func draw(in context: inout GraphicsContext, layers: Layers, time: Double) {
        drawGlow(in: &context, time: time)
        switch activity {
        case .sleeping: context.translateBy(x: 0, y: sin(time * 1.2) * 2)
        case .working: context.translateBy(x: 0, y: sin(time * 2.4) * 4)
        case .needsYou: context.translateBy(x: 0, y: -abs(sin(time * 5)) * 12)
        case .happy: context.translateBy(x: 0, y: -abs(sin(time * 3)) * 7)
        }
        for image in layers.back { context.draw(image, in: Self.artFrame) }
        if supply == .empty {
            // Closed: the upper shell comes down in front of the pearl.
            context.fill(ellipse(100, 136, 74, 13), with: .color(palette.rib))
            drawFan(in: &context, open: 0.62, inside: false, crest: layers.crest)
            drawBowl(in: &context)
            drawFace(in: &context, y: 112, time: time)
        } else {
            let asleep = activity == .sleeping
            let open = asleep ? 0.72 : supply == .low ? 0.86 : 1 + sin(time * 2.4) * 0.015
            let y = asleep ? 118.0 : 106
            drawFan(in: &context, open: open, inside: true, crest: layers.crest)
            context.fill(ellipse(100, 138, 74, 16), with: .color(Color(red: 0.56, green: 0.31, blue: 0.37)))
            context.fill(ellipse(100, y, 38, 38), with: .radialGradient(supply == .low ? Self.dullPearl : Self.pearl,
                                                                      center: .init(x: 88, y: y - 15), startRadius: 2, endRadius: 58))
            context.fill(ellipse(84, y - 21, 8, 5), with: .color(.white.opacity(supply == .low ? 0.3 : 0.9)))
            drawFace(in: &context, y: y - 2, time: time)
            // Things she wears on her face move with the pearl.
            var face = context
            face.translateBy(x: 0, y: y - 106)
            for image in layers.face { face.draw(image, in: Self.artFrame) }
            drawBowl(in: &context)
        }
        for image in layers.front { context.draw(image, in: Self.artFrame) }
        if extras { drawExtras(in: &context, time: time) }
    }

    /// Higher pearl ranks shine around her.
    private func drawGlow(in context: inout GraphicsContext, time: Double) {
        guard look.glow != .none else { return }
        let color = look.glow == .rose ? Color(red: 1, green: 0.7, blue: 0.79) : Color(red: 0.96, green: 0.82, blue: 0.48)
        let pulse = 1 + sin(time * 1.5) * 0.03
        context.fill(ellipse(100, 104, 104 * pulse, 104 * pulse),
                     with: .radialGradient(Gradient(colors: [color.opacity(0.55), color.opacity(0.2), color.opacity(0)]),
                                           center: .init(x: 100, y: 104), startRadius: 40, endRadius: 108 * pulse))
        guard look.glow == .rose else { return }
        for (index, spot) in [(14.0, 30.0), (186, 26), (192, 104)].enumerated() {
            let r = 8 * (0.7 + 0.3 * sin(time * 3 + Double(index) * 2)), x = spot.0, y = spot.1
            let star = Path { p in
                p.move(to: .init(x: x, y: y - r))
                for tip in [(r, 0.0), (0, r), (-r, 0), (0, -r)] { p.addQuadCurve(to: .init(x: x + tip.0, y: y + tip.1), control: .init(x: x, y: y)) }
            }
            context.fill(star, with: .color(Color(red: 1, green: 0.85, blue: 0.48)))
        }
    }

    private func drawFan(in context: inout GraphicsContext, open: Double, inside: Bool, crest: [Image]) {
        var layer = context
        layer.translateBy(x: 0, y: 138 * (1 - open))
        layer.scaleBy(x: 1, y: open)
        layer.fill(Self.fan, with: .linearGradient(inside ? palette.nacre : palette.shell,
                                                   startPoint: .init(x: 100, y: 25), endPoint: .init(x: 100, y: 134)))
        layer.stroke(Self.fanRibs, with: .color(inside ? palette.innerRib : palette.rib), style: line(3))
        layer.stroke(Self.fan, with: .color(palette.edge), style: line(5))
        // Things sitting on the shell move with it, without being squashed.
        var top = context
        top.translateBy(x: 0, y: 105 * (1 - open))
        for image in crest { top.draw(image, in: Self.artFrame) }
    }

    private func drawBowl(in context: inout GraphicsContext) {
        context.fill(Self.bowl, with: .linearGradient(palette.shell, startPoint: .init(x: 100, y: 134), endPoint: .init(x: 100, y: 188)))
        context.stroke(Self.bowlRibs, with: .color(palette.rib), style: line(3))
    }

    private func drawFace(in context: inout GraphicsContext, y: Double, time: Double) {
        let closed = supply == .empty
        let ink = closed ? Color(red: 1, green: 0.95, blue: 0.89) : Self.ink
        let worried = supply != .plenty
        let blinks = activity == .working && time.truncatingRemainder(dividingBy: 4) < 0.15
        let look = activity == .working ? sin(time * 1.5) * 2.5 : 0
        for side in [-1.0, 1] {
            let x = 100 + side * 15
            if closed || activity == .sleeping || blinks {
                context.stroke(curve(x, y, 6, bend: 6), with: .color(ink), style: line(4))
            } else if activity == .happy {
                context.stroke(curve(x, y + 3, 6, bend: -8), with: .color(ink), style: line(4))
            } else {
                let r = activity == .needsYou ? 7.5 : 5.5
                context.fill(ellipse(x + look, y, r * 0.85, r * 1.15), with: .color(ink))
                context.fill(ellipse(x + look + 1.8, y - 2.6, 1.8, 1.8), with: .color(.white))
                if worried {
                    let brow = Path { $0.move(to: .init(x: x - 6, y: y - 11 - side * 3)); $0.addLine(to: .init(x: x + 6, y: y - 11 + side * 3)) }
                    context.stroke(brow, with: .color(ink), style: line(3))
                }
            }
            context.fill(ellipse(x + side * 8, y + 10, 5.5, 3.4), with: .color(Color(red: 0.94, green: 0.47, blue: 0.55).opacity(0.55)))
        }
        if activity == .needsYou && !closed {
            context.fill(ellipse(100, y + 15, 4, 5), with: .color(ink))
        } else {
            let smile = worried ? -5.0 : activity == .happy ? 10 : 5
            context.stroke(curve(100, y + (worried ? 16 : 13), activity == .happy ? 8 : 5, bend: smile), with: .color(ink), style: line(3.4))
        }
    }

    /// A short curve centred on x: positive bends are smiles.
    private func curve(_ x: Double, _ y: Double, _ half: Double, bend: Double) -> Path {
        Path { $0.move(to: .init(x: x - half, y: y)); $0.addQuadCurve(to: .init(x: x + half, y: y), control: .init(x: x, y: y + bend)) }
    }

    private func drawExtras(in context: inout GraphicsContext, time: Double) {
        func phase(_ speed: Double, _ offset: Double) -> Double { (time * speed + offset).truncatingRemainder(dividingBy: 1) }
        switch activity {
        case .sleeping:
            for index in 0..<3 {
                let p = phase(0.35, Double(index) / 3), x = 148 + p * 28, y = 48 - p * 46, side = 8 + p * 8
                let z = Path { $0.addLines([.init(x: x, y: y), .init(x: x + side, y: y), .init(x: x, y: y + side), .init(x: x + side, y: y + side)]) }
                context.stroke(z, with: .color(Color(red: 0.5, green: 0.65, blue: 1).opacity(sin(p * .pi))), style: line(4))
            }
        case .working:
            for (index, spot) in [(40.0, 6.0), (160, 8), (146, 5), (54, 4)].enumerated() {
                let p = phase(0.45, Double(index) * 0.27)
                let bubble = ellipse(spot.0 + sin(time * 2 + Double(index)) * 3, 62 - p * 66, spot.1, spot.1)
                context.fill(bubble, with: .color(Color(red: 0.85, green: 0.96, blue: 0.98).opacity(sin(p * .pi) * 0.8)))
                context.stroke(bubble, with: .color(Color(red: 0.42, green: 0.76, blue: 0.83).opacity(sin(p * .pi))), lineWidth: 2.5)
            }
        case .needsYou:
            context.fill(ellipse(172, 34, 18, 18), with: .color(Color(red: 0.81, green: 0.07, blue: 0.15)))
            context.fill(Path(roundedRect: CGRect(x: 169.2, y: 22, width: 5.6, height: 15), cornerRadius: 2.8), with: .color(.white))
            context.fill(ellipse(172, 43, 3.2, 3.2), with: .color(.white))
        case .happy:
            for (index, spot) in [(26.0, 40.0, 1.0), (172, 30, 1.3), (184, 92, 0.8)].enumerated() {
                let r = 12 * spot.2 * (0.8 + 0.2 * sin(time * 4 + Double(index) * 2)), x = spot.0, y = spot.1
                let star = Path { p in
                    p.move(to: .init(x: x, y: y - r))
                    for tip in [(r, 0.0), (0, r), (-r, 0), (0, -r)] {
                        p.addQuadCurve(to: .init(x: x + tip.0, y: y + tip.1), control: .init(x: x, y: y))
                    }
                }
                context.fill(star, with: .color(Color(red: 0.96, green: 0.71, blue: 0.18)))
            }
            // The pearl just earned.
            context.fill(ellipse(168, 178, 11, 11), with: .radialGradient(Self.pearl, center: .init(x: 164, y: 174), startRadius: 1, endRadius: 16))
            context.stroke(ellipse(168, 178, 11, 11), with: .color(Color(red: 0.79, green: 0.66, blue: 0.78)), lineWidth: 1.5)
        }
    }
}

/// The pearl diver's rope. Divers tugged it to be pulled up, so it hangs from
/// the notch and tugs while an agent waits for the user.
struct RopeView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let sway = sin(time * 2.2) * 3, end = size.height - 18 - abs(sin(time * 4.5)) * 9
                let middle = size.width / 2
                let rope = Path { $0.move(to: .init(x: middle, y: 0)); $0.addQuadCurve(to: .init(x: middle + sway, y: end), control: .init(x: middle - sway, y: end / 2)) }
                let loop = Path(ellipseIn: CGRect(x: middle + sway - 6, y: end, width: 12, height: 14))
                let light = GraphicsContext.Shading.color(Color(red: 0.85, green: 0.7, blue: 0.48))
                let dark = GraphicsContext.Shading.color(Color(red: 0.55, green: 0.39, blue: 0.2))
                for path in [rope, loop] {
                    context.stroke(path, with: dark, lineWidth: 5)
                    context.stroke(path, with: light, lineWidth: 3.4)
                    context.stroke(path, with: dark, style: StrokeStyle(lineWidth: 3.4, dash: [1, 4]))
                }
            }
        }
        .frame(width: 30, height: 56)
        .accessibilityHidden(true)
    }
}

/// A limit as a small labelled bar.
struct LimitBar: View {
    let title: String
    let window: AgentMonitor.Window?

    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text(title).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text(window.map { "\(Int($0.used.rounded()))%" } ?? "–").monospacedDigit()
            }
            .font(.system(size: 11, weight: .medium))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(color).frame(width: proxy.size.width * min(1, (window?.used ?? 0) / 100))
                }
            }
            .frame(height: 4)
        }
        .help(window.map { "Resets \($0.resetDate.formatted(date: .abbreviated, time: .shortened))" } ?? "Not known yet")
    }

    private var color: Color {
        let used = window?.used ?? 0
        return used >= 100 ? .red : used >= 80 ? .orange : Color(red: 0.4, green: 0.7, blue: 1)
    }
}
