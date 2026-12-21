import AppKit
import SwiftUI
import DaozaiCore

/// Borderless non-activating floating panel that seamlessly docks to the top edge / MacBook notch.
public final class IslandPanel: NSPanel {
    public var allowKeyFocus: Bool = false

    public override var canBecomeKey: Bool { allowKeyFocus }
    public override var canBecomeMain: Bool { false }
}

@MainActor
public final class IslandWindowController: NSObject {
    public let panel: IslandPanel
    private let viewModel: DaozaiViewModel
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var scrollMonitor: Any?
    private var keyMonitor: Any?
    private var hoverEnterTimer: Timer?
    private var hoverLeaveTimer: Timer?
    private var pointerTimer: Timer?
    private var lastScrollFlipAt: Date = .distantPast
    private var lastFullscreenCheckAt: Date = .distantPast
    private var lastHitState: Bool = false
    private var lastInsideHoverZone: Bool = false
    private var activeScreenName: String = ""
    private var isFadedForFullscreen: Bool = false

    /// Generous transparent canvas hosting both collapsed pill and expanded cards without resizing the NSWindow mid-animation.
    public static let canvasWidth: CGFloat = 620
    public static let canvasHeight: CGFloat = 340

    public init(viewModel: DaozaiViewModel) {
        self.viewModel = viewModel

        let frame = NSRect(x: 0, y: 0, width: Self.canvasWidth, height: Self.canvasHeight)
        let panel = IslandPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 3)
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]
        self.panel = panel

        super.init()

        let rootView = IslandRootView(viewModel: viewModel)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView

        repositionOnScreen()
        syncCaptureExclusion()
        installMonitors()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        hoverEnterTimer?.invalidate()
        hoverLeaveTimer?.invalidate()
        pointerTimer?.invalidate()
    }

    public func show() {
        repositionOnScreen()
        panel.orderFrontRegardless()
    }

    public func syncCaptureExclusion() {
        panel.sharingType = viewModel.settings.excludeFromCapture ? .none : .readOnly
    }

    public func setKeyFocusAllowed(_ allowed: Bool) {
        panel.allowKeyFocus = allowed
        if allowed {
            panel.ignoresMouseEvents = false
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.resignKey()
        }
    }

    @objc private func handleScreenChange() {
        repositionOnScreen()
    }

    public func repositionOnScreen() {
        guard let screen = preferredScreen() else { return }
        activeScreenName = screen.localizedName
        let screenFrame = screen.frame
        let scale = CGFloat(viewModel.settings.scale)
        let width = Self.canvasWidth * max(0.8, min(1.4, scale))
        let height = Self.canvasHeight * max(0.8, min(1.4, scale))

        let hasHardwareNotch = screen.safeAreaInsets.top > 0
        viewModel.hasHardwareNotch = hasHardwareNotch
        viewModel.hardwareNotchHeight = screen.safeAreaInsets.top
        if hasHardwareNotch,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea {
            viewModel.hardwareNotchWidth = max(160, rightArea.minX - leftArea.maxX)
        } else {
            viewModel.hardwareNotchWidth = 0
        }
        viewModel.menuBarHeight = max(24, screen.frame.maxY - screen.visibleFrame.maxY)

        let centerX = screenFrame.midX + CGFloat(viewModel.settings.horizontalOffset)
        let originX = round(centerX - width / 2.0)
        // Dock flush to very top of the screen (AppKit Y grows upward)
        let originY = round(screenFrame.maxY - height)
        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
    }

    private func preferredScreen() -> NSScreen? {
        let pref = viewModel.settings.displayName
        if pref == "__follow_mouse__" {
            let mouse = NSEvent.mouseLocation
            if let underMouse = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
                return underMouse
            }
        }
        if !pref.isEmpty && pref != "__follow_mouse__",
           let match = NSScreen.screens.first(where: { $0.localizedName == pref }) {
            return match
        }
        return NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func installMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            Task { @MainActor in
                self?.evaluatePointer()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]) { [weak self] event in
            self?.evaluatePointer()
            return event
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            self?.handleScrollWheel(event)
            return event
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.viewModel.isExpanded, !self.viewModel.isEditingInput else { return event }
            switch event.keyCode {
            case 123: // Left arrow
                self.viewModel.previousPage()
                return nil
            case 124: // Right arrow
                self.viewModel.nextPage()
                return nil
            case 53: // Escape
                self.viewModel.isPinnedOpen = false
                self.viewModel.collapse()
                return nil
            default:
                return event
            }
        }

        // Low-overhead fallback timer handles file-drag hover over collapsed island and pet eye tracking.
        pointerTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.evaluatePointer()
            }
        }
    }

    private func handleScrollWheel(_ event: NSEvent) {
        guard viewModel.isExpanded, !viewModel.isEditingInput else { return }
        // Use horizontal scroll (or Shift + vertical scroll) for page turning, leaving vertical scroll for lists
        let dx = event.scrollingDeltaX
        let dy = event.modifierFlags.contains(.shift) ? event.scrollingDeltaY : 0
        let delta = abs(dx) >= abs(dy) ? dx : dy
        guard abs(delta) > 14 else { return }
        let now = Date()
        guard now.timeIntervalSince(lastScrollFlipAt) > 0.28 else { return }
        lastScrollFlipAt = now
        if delta < 0 {
            viewModel.nextPage()
        } else {
            viewModel.previousPage()
        }
    }

    private func evaluatePointer() {
        let mouse = NSEvent.mouseLocation
        // Follow cursor across displays cleanly while collapsed
        if viewModel.settings.displayName == "__follow_mouse__",
           !viewModel.isExpanded,
           !viewModel.isPinnedOpen,
           let underMouse = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
           underMouse.localizedName != activeScreenName {
            repositionOnScreen()
        }
        let frame = panel.frame
        let scale = CGFloat(max(0.8, min(1.4, viewModel.settings.scale)))

        // Convert AppKit global point (bottom-left origin) into unscaled top-left canvas coordinates
        let canvasCenterX = Self.canvasWidth / 2.0
        let localX = canvasCenterX + (mouse.x - frame.midX) / scale
        let localY = (frame.maxY - mouse.y) / scale

        viewModel.updatePointer(localPoint: CGPoint(x: localX, y: localY), canvasWidth: Self.canvasWidth)

        let activeSize = viewModel.currentVisualSize
        let topOffset: CGFloat = viewModel.settings.form == .capsule
            ? (viewModel.hasHardwareNotch ? viewModel.hardwareNotchHeight + 6 : 6)
            : 0

        let interactiveRect = IslandHitGeometry.interactiveRect(
            canvasWidth: Self.canvasWidth,
            activeSize: activeSize,
            topOffset: topOffset,
            isExpanded: viewModel.isExpanded
        )
        let hoverExpandRect = IslandHitGeometry.collapsedHoverExpandRect(
            canvasWidth: Self.canvasWidth,
            activeSize: activeSize,
            topOffset: topOffset,
            hasHardwareNotch: viewModel.hasHardwareNotch,
            hardwareNotchHeight: viewModel.hardwareNotchHeight,
            isNotchForm: viewModel.settings.form == .notch,
            hasActiveToast: viewModel.activeToast != nil
        )

        let localPt = CGPoint(x: localX, y: localY)
        let isInsideInteractive = interactiveRect.contains(localPt)
        let isInsideHoverExpand = !hoverExpandRect.isNull && hoverExpandRect.contains(localPt)
        let isPeekingTopEdge = localY >= 0 && localY <= 4 && abs(localX - canvasCenterX) <= 110
        let isMouseDown = NSEvent.pressedMouseButtons != 0
        let isFileDrag = isMouseDown && NSPasteboard(name: .drag).canReadObject(forClasses: [NSURL.self], options: nil)

        // Throttled fullscreen auto-avoidance check (every 0.75s)
        let now = Date()
        if now.timeIntervalSince(lastFullscreenCheckAt) >= 0.75 {
            lastFullscreenCheckAt = now
            if viewModel.settings.autoHideInFullscreen, let screen = preferredScreen() {
                viewModel.isFullscreenActive = FullscreenDetector.isFullscreenActive(on: screen)
            } else {
                viewModel.isFullscreenActive = false
            }
        }

        let shouldHide = viewModel.settings.autoHideInFullscreen
            && viewModel.isFullscreenActive
            && !viewModel.isExpanded
            && !viewModel.isPinnedOpen
            && !isPeekingTopEdge

        if shouldHide != isFadedForFullscreen {
            isFadedForFullscreen = shouldHide
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                panel.animator().alphaValue = shouldHide ? 0.0 : 1.0
            }
        }

        if shouldHide {
            cancelHoverEnter()
            if lastHitState {
                lastHitState = false
                panel.ignoresMouseEvents = true
            }
            viewModel.isHoveringIsland = false
            return
        }

        if isInsideInteractive != lastHitState || viewModel.isEditingInput {
            lastHitState = isInsideInteractive
            panel.ignoresMouseEvents = !(isInsideInteractive || viewModel.isEditingInput)
        }

        if viewModel.isExpanded {
            cancelHoverEnter()
            lastInsideHoverZone = isInsideHoverExpand
            if isInsideInteractive {
                hoverLeaveTimer?.invalidate()
                hoverLeaveTimer = nil
                viewModel.isHoveringIsland = true
            } else {
                viewModel.isHoveringIsland = false
                guard !viewModel.isPinnedOpen, !viewModel.isEditingInput else { return }
                if hoverLeaveTimer == nil {
                    hoverLeaveTimer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: false) { [weak self] _ in
                        Task { @MainActor in
                            guard let self else { return }
                            self.hoverLeaveTimer = nil
                            if !self.viewModel.isHoveringIsland && !self.viewModel.isPinnedOpen && !self.viewModel.isEditingInput {
                                self.viewModel.collapse()
                            }
                        }
                    }
                }
            }
        } else {
            // Collapsed state: strict hover-expand zone + dwell delay + block non-file drags
            hoverLeaveTimer?.invalidate()
            hoverLeaveTimer = nil
            viewModel.isHoveringIsland = isInsideHoverExpand

            let canTriggerHover = viewModel.settings.hoverToExpand
                && (isInsideHoverExpand || (isFileDrag && isInsideInteractive))
                && (!isMouseDown || isFileDrag)

            if canTriggerHover {
                if hoverEnterTimer == nil && !lastInsideHoverZone {
                    let delay = isFileDrag ? 0.05 : max(0.04, min(0.6, viewModel.settings.hoverExpandDelay))
                    hoverEnterTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                        Task { @MainActor in
                            guard let self else { return }
                            self.hoverEnterTimer = nil
                            guard !self.viewModel.isExpanded else { return }
                            let stillMouseDown = NSEvent.pressedMouseButtons != 0
                            let stillFileDrag = stillMouseDown && NSPasteboard(name: .drag).canReadObject(forClasses: [NSURL.self], options: nil)
                            if stillMouseDown && !stillFileDrag { return }
                            if stillFileDrag {
                                self.viewModel.selectPage(.shelf)
                                self.viewModel.expand()
                            } else if self.viewModel.isHoveringIsland && self.viewModel.activeToast == nil {
                                self.viewModel.expand()
                            }
                        }
                    }
                }
                lastInsideHoverZone = true
            } else {
                cancelHoverEnter()
                lastInsideHoverZone = false
            }
        }
    }

    private func cancelHoverEnter() {
        hoverEnterTimer?.invalidate()
        hoverEnterTimer = nil
    }
}
