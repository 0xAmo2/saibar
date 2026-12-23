import AppKit
import SwiftUI

/// Floating window for Dana. A press that moves drags it, and one that
/// doesn't is a click; buttons in the bubble below keep working as usual.
private final class PetPanel: NSPanel {
    var onClick: () -> Void = {}
    var onDrop: (_ start: NSPoint) -> Void = { _ in }
    private var press: (mouse: NSPoint, origin: NSPoint)?
    private var isDragging = false

    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override func sendEvent(_ event: NSEvent) {
        let mouse = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown where event.locationInWindow.y > frame.height - PetController.petSize - PetController.margin * 2:
            press = (mouse, frame.origin)
            isDragging = false
        case .leftMouseDragged where press != nil:
            guard let press else { return }
            let dx = mouse.x - press.mouse.x, dy = mouse.y - press.mouse.y
            if isDragging || hypot(dx, dy) > 4 {
                isDragging = true
                setFrameOrigin(NSPoint(x: press.origin.x + dx, y: press.origin.y + dy))
            }
        case .leftMouseUp where press != nil:
            let start = press?.origin ?? frame.origin
            press = nil
            if isDragging { onDrop(start) } else { onClick() }
        default:
            super.sendEvent(event)
        }
    }
}

/// Shows Dana on the screen, and moves her in and out of the island.
@MainActor
final class PetController {
    nonisolated static let petSize: CGFloat = 96
    /// Room around her for what she wears.
    nonisolated static let margin: CGFloat = 12
    private static let closedSize = CGSize(width: petSize + margin * 2, height: petSize + margin * 2)
    private static let openSize = CGSize(width: 250, height: 275)

    private let model: IslandModel
    /// Middle of the notch, at the top edge of its screen.
    private let notchPoint: () -> NSPoint
    private let panel: PetPanel
    private var isOpen = false
    private var isShown = false

    init(model: IslandModel, notchPoint: @escaping () -> NSPoint) {
        self.model = model
        self.notchPoint = notchPoint
        panel = PetPanel(contentRect: NSRect(origin: .zero, size: Self.closedSize),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar // below the island, so it slips behind it
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.onClick = { [weak self] in self?.setOpen(!(self?.isOpen ?? false)) }
        panel.onDrop = { [weak self] start in self?.dropped(from: start) }
        setContent()
        update()
    }

    /// Matches the window to the settings, animating any move.
    func update() {
        let shouldShow = model.settings.showPet && !model.settings.petInIsland
        guard shouldShow != isShown else { return }
        isShown = shouldShow
        if shouldShow {
            panel.setFrame(notchFrame, display: true)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            animate(to: NSRect(origin: homeOrigin, size: Self.closedSize), alpha: 1)
        } else {
            isOpen = false
            setContent()
            animate(to: model.settings.showPet ? notchFrame : panel.frame, alpha: 0) { [weak self] in
                guard let self, !self.isShown else { return }
                self.panel.orderOut(nil)
            }
        }
    }

    private var notchFrame: NSRect {
        let point = notchPoint()
        return NSRect(x: point.x - Self.closedSize.width / 2, y: point.y - Self.closedSize.height,
                      width: Self.closedSize.width, height: Self.closedSize.height)
    }

    /// Where it was left, or the top right if that is no longer on a screen.
    private var homeOrigin: NSPoint {
        if let saved = model.settings.petOrigin {
            let frame = NSRect(origin: saved, size: Self.closedSize)
            if NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) { return saved }
        }
        let area = (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame ?? .zero
        return NSPoint(x: area.maxX - 150, y: area.maxY - 170)
    }

    private func dropped(from start: NSPoint) {
        let mouse = NSEvent.mouseLocation, notch = notchPoint()
        let reach = CGSize(width: max(model.size.width / 2, 130), height: max(model.size.height, 70))
        if abs(mouse.x - notch.x) < reach.width && notch.y - mouse.y < reach.height {
            savePosition(origin: start)
            model.settings.petInIsland = true // calls update()
        } else {
            savePosition(origin: panel.frame.origin)
        }
    }

    /// Positions are saved as if the bubble were closed.
    private func savePosition(origin: NSPoint) {
        model.settings.petOrigin = closedFrame(for: NSRect(origin: origin, size: panel.frame.size)).origin
    }

    private func closedFrame(for frame: NSRect) -> NSRect {
        NSRect(x: frame.midX - Self.closedSize.width / 2, y: frame.maxY - Self.closedSize.height,
               width: Self.closedSize.width, height: Self.closedSize.height)
    }

    /// Opens or closes the bubble, keeping Dana where it is.
    private func setOpen(_ open: Bool) {
        isOpen = open
        let old = panel.frame, size = open ? Self.openSize : Self.closedSize
        setContent()
        panel.setFrame(NSRect(x: old.midX - size.width / 2, y: old.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    private func setContent() {
        let host = IslandHostingView(rootView: PetView(model: model, isOpen: isOpen))
        host.safeAreaRegions = []
        host.sizingOptions = []
        panel.contentView = host
    }

    private func animate(to frame: NSRect, alpha: CGFloat, completion: @escaping @MainActor () -> Void = {}) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.45
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = alpha
        }, completionHandler: { MainActor.assumeIsolated { completion() } })
    }
}

/// Dana, with her speech bubble when open.
struct PetView: View {
    let model: IslandModel
    let isOpen: Bool

    var body: some View {
        VStack(spacing: 0) {
            DanaView(activity: model.agents.activity, supply: model.agents.supply, size: PetController.petSize, look: model.danaLook)
                .padding(PetController.margin)
            if isOpen { bubble }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.agents.headline).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(model.agents.forecast).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            }
            ForEach(model.agents.usage.prefix(2)) { LimitBar($0) }
            PearlCount(pearls: model.agents.pearls)
            HStack {
                Button("Into the island") { model.settings.petInIsland = true }
                Spacer()
                Button("Settings") { model.openSettings() }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color(red: 0.5, green: 0.75, blue: 1))
        }
        .padding(14)
        .foregroundStyle(.white)
        .background(.black.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 6)
    }
}

/// Pearls collected from finished tasks.
struct PearlCount: View {
    let pearls: Int

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(RadialGradient(colors: [.white, Color(red: 0.85, green: 0.76, blue: 0.86)],
                                     center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: 9))
                .frame(width: 10, height: 10)
            Text(pearls == 1 ? "1 pearl collected" : "\(pearls) pearls collected")
        }
        .font(.system(size: 11, weight: .medium))
    }
}
