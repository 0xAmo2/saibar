import AppKit
import Carbon
import SwiftUI

/// Borderless overlay that takes the keyboard only while you type in it.
final class IslandPanel: NSPanel {
    var onScroll: (NSEvent) -> Void = { _ in }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel { onScroll(event) } else { super.sendEvent(event) }
    }

    /// Only while open, so typing in it works; hovering never takes the
    /// keyboard, only a click in the island does.
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
    // Stop AppKit from pushing the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Lets buttons react to the first click even though the panel is never key.
final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns the panel, its position, and hover tracking.
@MainActor
final class IslandController {
    let model: IslandModel
    private let panel: IslandPanel
    private var monitors: [Any] = []
    private var exitPoll: Timer?
    private var keyboardHandBack: Task<Void, Never>?
    private var openTimer: Timer?
    private var swipe = PageSwipe()
    private var noteKey: HotKey?

    init(settings: AppSettings, openSettings: @escaping () -> Void) {
        model = IslandModel(settings: settings)
        model.openSettings = openSettings
        panel = IslandPanel(contentRect: NSRect(origin: .zero, size: IslandModel.panelSize),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar + 1
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let host = IslandHostingView(rootView: IslandView(model: model))
        host.safeAreaRegions = [] // otherwise content is pushed below the notch
        host.sizingOptions = []
        panel.contentView = host
        panel.onScroll = { [weak self] event in
            guard let self else { return }
            let step = self.swipe.turn(by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY),
                                       phase: event.phase, momentum: event.momentumPhase)
            if step != 0 { self.model.turnPage(by: step) }
        }

        model.close = { [weak self] in self?.setExpanded(false) }

        reposition()
        panel.orderFrontRegardless()
        updateShortcut()
        settings.onChange { [weak self] in self?.updateShortcut() }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }
        trackMouse()
    }

    private func updateShortcut() {
        let wanted = model.settings.noteShortcut && model.settings.showNotes
        guard wanted != (noteKey != nil) else { return }
        noteKey?.unregister()
        noteKey = wanted ? HotKey(key: kVK_ANSI_N, modifiers: controlKey | optionKey) { [weak self] in self?.openNotes() } : nil
    }

    /// Opens the island on Notes and takes the keyboard, wherever the pointer is.
    func openNotes() {
        model.startNote()
        guard model.isPinned else { return }
        setExpanded(true)
        panel.makeKey()
    }

    /// Middle of the notch, at the top edge of its screen.
    var notchPoint: NSPoint { NSPoint(x: panel.frame.midX, y: panel.frame.maxY) }

    private func reposition() {
        // Prefer the built-in notched display, then the one with the menu bar.
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
                ?? NSScreen.screens.first else { return }
        model.notch = NotchMetrics(screen: screen)
        let size = IslandModel.panelSize
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2,
                              y: screen.frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    // The panel is larger than the visible island, so it ignores the mouse
    // except while the pointer is over the island itself. Everything else
    // falls through to whatever is underneath.
    private func trackMouse() {
        // A click in another app closes an island the note shortcut opened.
        if let clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.isExpanded, self.model.isPinned else { return }
                self.setExpanded(false)
            }
        }) { monitors.append(clicks) }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHover() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.updateHover() }
            return event
        }) { monitors.append(local) }
    }

    private func pointerIsInside() -> Bool {
        let size = model.hoverSize
        // Extends past the top edge, where the pointer rests at maxY exactly.
        let area = NSRect(x: panel.frame.midX - size.width / 2,
                          y: panel.frame.maxY - size.height,
                          width: size.width, height: size.height + 2)
        return area.contains(NSEvent.mouseLocation)
    }

    private func updateHover() {
        // Only the note shortcut keeps it open without the pointer: a field you
        // clicked into closes with the island, and its text waits for you.
        let inside = pointerIsInside() || (model.isExpanded && model.isPinned)
        if !inside {
            openTimer?.invalidate()
            openTimer = nil
        }
        guard inside != model.isExpanded else { return }
        let delay = model.settings.openDelay
        guard inside, delay > 0 else { return setExpanded(inside) }
        guard openTimer == nil else { return }
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.openTimer = nil
                if self.pointerIsInside() { self.setExpanded(true) }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        openTimer = timer
    }

    /// Gives the keyboard back to the app underneath once the island has
    /// closed. Hiding and showing the panel is what hands it over, and doing
    /// that mid-animation would cut the close short.
    private func handBackKeyboard() {
        keyboardHandBack?.cancel()
        keyboardHandBack = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard let self, !Task.isCancelled, !self.model.isExpanded, self.panel.isKeyWindow else { return }
            self.panel.orderOut(nil)
            self.panel.orderFrontRegardless()
        }
    }

    private func setExpanded(_ inside: Bool) {
        if !inside && panel.isKeyWindow {
            // Stop editing now, so the field doesn't change while the island shrinks.
            panel.makeFirstResponder(nil)
            handBackKeyboard()
        }
        panel.allowsKey = inside
        model.isExpanded = inside
        panel.ignoresMouseEvents = !inside
        exitPoll?.invalidate()
        exitPoll = nil
        if inside {
            if model.settings.haptics {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            // A non-key panel may not receive mouse-moved events, so poll for
            // the pointer leaving, but only while expanded.
            let poll = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateHover() }
            }
            RunLoop.main.add(poll, forMode: .common)
            exitPoll = poll
        }
    }
}
