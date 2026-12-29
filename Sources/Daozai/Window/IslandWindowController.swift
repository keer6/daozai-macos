import AppKit
import SwiftUI
import DaozaiCore

/// Borderless non-activating floating panel that docks to the top, left, or right screen edge.
public final class IslandPanel: NSPanel {
    public var allowKeyFocus: Bool = false

    public override var canBecomeKey: Bool { allowKeyFocus }
    public override var canBecomeMain: Bool { false }
}

private final class IslandDropContainerView: NSView {
    var onDragEntered: ((NSDraggingInfo) -> NSDragOperation)?
    var onDragUpdated: ((NSDraggingInfo) -> NSDragOperation)?
    var onDragExited: ((NSDraggingInfo?) -> Void)?
    var onPerformDrop: ((NSDraggingInfo) -> Bool)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onDragEntered?(sender) ?? []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        onDragUpdated?(sender) ?? []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragExited?(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onPerformDrop?(sender) ?? false
    }
}

@MainActor
public final class IslandWindowController: NSObject {
    public let panel: IslandPanel
    private let viewModel: DaozaiViewModel
    private let containerView: IslandDropContainerView
    private let hostingView: NSHostingView<IslandRootView>

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var scrollMonitor: Any?
    private var keyMonitor: Any?
    private var hoverEnterTimer: Timer?
    private var hoverLeaveTimer: Timer?
    private var pointerTimer: Timer?
    private var dragWakeTimer: Timer?
    private var oledStepTimer: Timer?

    private var lastFullscreenCheckAt: Date = .distantPast
    private var lastOcclusionCheckAt: Date = .distantPast
    private var lastHitState: Bool = false
    private var lastInsideHoverZone: Bool = false
    private var activeScreenName: String = ""
    private var activeDockEdge: IslandDockEdge = .top
    private var isFadedForFullscreen: Bool = false

    private var swipeStateMachine = TrackpadSwipeStateMachine()
    private var oledShiftOriginDate: Date = Date()
    private var currentPixelShift: CGPoint = .zero
    private var fileDragTracker = FileDragSessionTracker(initialChangeCount: NSPasteboard(name: .drag).changeCount)
    private var didAutoExpandForDrag: Bool = false
    private var didDropInCurrentDrag: Bool = false
    private var dragStartShelfCount: Int = 0

    // MARK: - M3/M5 Cross-Milestone Callbacks & State

    public var onOcclusionChanged: ((Bool) -> Void)?
    public var onDragTargetChanged: ((Bool) -> Void)?
    public var onDragAutoExpandToShelf: (() -> Void)?
    public var onDragExitCollapse: (() -> Void)?
    public var horizontalScrollRectsProvider: (() -> [CGRect])?

    public private(set) var isOccluded: Bool = false
    public private(set) var isDragTargeted: Bool = false

    /// Generous transparent canvas hosting both collapsed pill and expanded cards without resizing the NSWindow mid-animation.
    public static let canvasWidth: CGFloat = 620
    public static let canvasHeight: CGFloat = 340
    public static let sideCanvasWidth: CGFloat = 520
    public static let sideCanvasHeight: CGFloat = 420

    public static func canvasSize(for dockEdge: IslandDockEdge) -> CGSize {
        switch dockEdge {
        case .top:
            return CGSize(width: canvasWidth, height: canvasHeight)
        case .left, .right:
            return CGSize(width: sideCanvasWidth, height: sideCanvasHeight)
        }
    }

    public init(viewModel: DaozaiViewModel) {
        self.viewModel = viewModel
        self.activeDockEdge = viewModel.settings.dockEdge

        let initialCanvas = Self.canvasSize(for: viewModel.settings.dockEdge)
        let frame = NSRect(x: 0, y: 0, width: initialCanvas.width, height: initialCanvas.height)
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

        let container = IslandDropContainerView(frame: NSRect(origin: .zero, size: initialCanvas))
        let rootView = IslandRootView(viewModel: viewModel)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.frame = container.bounds
        hostingView.autoresizingMask = [.width, .height]
        container.addSubview(hostingView)
        panel.contentView = container

        self.containerView = container
        self.hostingView = hostingView

        super.init()

        wireContainerDragHandlers()
        repositionOnScreen()
        syncCaptureExclusion()
        installMonitors()
        scheduleOLEDStepTimerIfNeeded()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        hoverEnterTimer?.invalidate()
        hoverLeaveTimer?.invalidate()
        pointerTimer?.invalidate()
        dragWakeTimer?.invalidate()
        oledStepTimer?.invalidate()
    }

    public func show() {
        repositionOnScreen()
        panel.orderFrontRegardless()
        evaluatePointer()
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
            ensurePointerTimerRunning()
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
        let dockEdge = viewModel.settings.dockEdge
        if dockEdge != activeDockEdge {
            activeDockEdge = dockEdge
            currentPixelShift = .zero
            oledShiftOriginDate = Date()
        }

        let screenFrame = screen.frame
        let visibleFrame = screen.visibleFrame
        let scale = currentScale()
        let baseCanvas = Self.canvasSize(for: dockEdge)
        let width = round(baseCanvas.width * scale)
        let height = round(baseCanvas.height * scale)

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
        viewModel.menuBarHeight = max(24, screenFrame.maxY - visibleFrame.maxY)

        let originX: CGFloat
        let originY: CGFloat

        switch dockEdge {
        case .top:
            let centerX = screenFrame.midX + CGFloat(viewModel.settings.horizontalOffset)
            originX = round(centerX - width / 2.0)
            originY = round(screenFrame.maxY - height)
        case .left:
            originX = round(screenFrame.minX)
            let centeredY = visibleFrame.midY - height / 2.0
            let minY = visibleFrame.minY
            let maxY = max(minY, visibleFrame.maxY - height)
            originY = round(min(maxY, max(minY, centeredY)))
        case .right:
            originX = round(screenFrame.maxX - width)
            let centeredY = visibleFrame.midY - height / 2.0
            let minY = visibleFrame.minY
            let maxY = max(minY, visibleFrame.maxY - height)
            originY = round(min(maxY, max(minY, centeredY)))
        }

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        applyPixelShiftFrame()
        scheduleOLEDStepTimerIfNeeded()
    }

    // MARK: - Drag Destination Wiring

    private func wireContainerDragHandlers() {
        containerView.onDragEntered = { [weak self] sender in
            guard let self else { return [] }
            guard sender.draggingSource == nil, Self.draggingInfoHasFileURLs(sender) else { return [] }
            self.fileDragTracker.markExternalDragEntered(dragChangeCount: NSPasteboard(name: .drag).changeCount)
            self.ensurePointerTimerRunning()
            self.handleFileDragEntered(fromPasteboard: sender.draggingPasteboard)
            return .copy
        }

        containerView.onDragUpdated = { [weak self] sender in
            guard let self else { return [] }
            guard sender.draggingSource == nil, Self.draggingInfoHasFileURLs(sender) else { return [] }
            self.fileDragTracker.markExternalDragEntered(dragChangeCount: NSPasteboard(name: .drag).changeCount)
            self.ensurePointerTimerRunning()
            return .copy
        }

        containerView.onDragExited = { [weak self] sender in
            guard let self else { return }
            let scale = self.currentScale()
            let dockEdge = self.viewModel.settings.dockEdge
            let canvasSize = Self.canvasSize(for: dockEdge)
            let edgeOffset = self.currentEdgeOffset(for: dockEdge)
            let activeRect = IslandHitGeometry.interactiveRect(
                canvasSize: canvasSize,
                activeSize: self.viewModel.currentVisualSize,
                edgeOffset: edgeOffset,
                dockEdge: dockEdge,
                isExpanded: self.viewModel.isExpanded,
                isFileDrag: true
            )
            if let sender {
                let winPt = sender.draggingLocation
                let localPt = CGPoint(
                    x: winPt.x / scale - self.currentPixelShift.x,
                    y: (self.panel.frame.height - winPt.y) / scale - self.currentPixelShift.y
                )
                if activeRect.contains(localPt) {
                    return
                }
            }
            self.handleFileDragExitedWithoutDrop()
        }

        containerView.onPerformDrop = { [weak self] sender in
            guard let self else { return false }
            guard sender.draggingSource == nil else { return false }
            let urls = (sender.draggingPasteboard.readObjects(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            ) as? [URL]) ?? []
            guard !urls.isEmpty else { return false }
            self.didDropInCurrentDrag = true
            self.didAutoExpandForDrag = false
            self.setDragTargeted(false)
            self.fileDragTracker.markMouseUp(dragChangeCount: NSPasteboard(name: .drag).changeCount)
            self.viewModel.addShelfFiles(urls)
            self.viewModel.selectPage(.shelf)
            self.viewModel.shelfSubTab = 0
            self.viewModel.expand()
            if self.viewModel.settings.keepOpenOnShelfDrop {
                self.viewModel.isPinnedOpen = true
            }
            return true
        }
    }

    private func evaluateExternalFileDrag(isMouseDown: Bool) -> Bool {
        let dragPB = NSPasteboard(name: .drag)
        let currentChangeCount = dragPB.changeCount
        let hasFileURLs: Bool
        if isMouseDown && currentChangeCount != fileDragTracker.lastObservedChangeCount {
            hasFileURLs = Self.dragPasteboardHasFileURLs()
        } else {
            hasFileURLs = fileDragTracker.isExternalFileDragActive
        }
        return fileDragTracker.evaluate(
            isMouseDown: isMouseDown,
            dragChangeCount: currentChangeCount,
            pasteboardHasFileURLs: hasFileURLs
        )
    }

    private static func draggingInfoHasFileURLs(_ info: NSDraggingInfo) -> Bool {
        info.draggingPasteboard.canReadObject(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
    }

    private static func dragPasteboardHasFileURLs() -> Bool {
        NSPasteboard(name: .drag).canReadObject(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
    }

    private func handleFileDragEntered(fromPasteboard pasteboard: NSPasteboard? = nil) {
        if !isDragTargeted {
            dragStartShelfCount = viewModel.shelfItems.count
            didDropInCurrentDrag = false
        }
        setDragTargeted(true)

        if !viewModel.isExpanded && !viewModel.isPinnedOpen {
            didAutoExpandForDrag = true
            if let onDragAutoExpandToShelf {
                onDragAutoExpandToShelf()
            } else {
                viewModel.openPage(.shelf)
                viewModel.shelfSubTab = 0
            }
        } else if viewModel.currentPage != .shelf {
            viewModel.selectPage(.shelf)
            viewModel.shelfSubTab = 0
        }
    }

    private func handleFileDragExitedWithoutDrop() {
        setDragTargeted(false)
        if viewModel.shelfItems.count > dragStartShelfCount {
            didDropInCurrentDrag = true
        }
        let dropped = didDropInCurrentDrag
        didDropInCurrentDrag = false

        if dropped {
            didAutoExpandForDrag = false
            if viewModel.settings.keepOpenOnShelfDrop {
                viewModel.isPinnedOpen = true
            }
            return
        }

        if didAutoExpandForDrag {
            didAutoExpandForDrag = false
            if !viewModel.isPinnedOpen && !viewModel.settings.keepOpenOnShelfDrop {
                if let onDragExitCollapse {
                    onDragExitCollapse()
                } else {
                    viewModel.collapse()
                }
            }
        }
    }

    // MARK: - Monitors & Timers

    private func installMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let isMouseUp = (event.type == .leftMouseUp)
            Task { @MainActor in
                guard let self else { return }
                if isMouseUp {
                    self.fileDragTracker.markMouseUp(dragChangeCount: NSPasteboard(name: .drag).changeCount)
                }
                self.evaluatePointer(forceMouseUp: isMouseUp)
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]) { [weak self] event in
            guard let self else { return event }
            var forceMouseUp = false
            switch event.type {
            case .leftMouseDown:
                self.fileDragTracker.markLocalMouseDown(dragChangeCount: NSPasteboard(name: .drag).changeCount)
            case .leftMouseUp:
                self.fileDragTracker.markMouseUp(dragChangeCount: NSPasteboard(name: .drag).changeCount)
                forceMouseUp = true
            default:
                break
            }
            self.evaluatePointer(forceMouseUp: forceMouseUp)
            return event
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            self?.handleScrollWheel(event)
            return event
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.viewModel.isExpanded, !self.viewModel.isEditingInput else { return event }
            let mods = event.modifierFlags.intersection([.command, .option, .control])
            guard mods.isEmpty else { return event }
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
            case 49: // Space (Play/Pause on Music page)
                if self.viewModel.currentPage == .music {
                    self.viewModel.mediaTogglePlayPause()
                    return nil
                }
                return event
            default:
                // Number keys 1..9 jump directly to the 1st..9th enabled page
                if let chars = event.charactersIgnoringModifiers, chars.count == 1,
                   let digit = Int(chars), (1...9).contains(digit) {
                    let pages = self.viewModel.enabledPages
                    if pages.indices.contains(digit - 1) {
                        self.viewModel.selectPage(pages[digit - 1])
                        return nil
                    }
                }
                return event
            }
        }

        // Lightweight 0.25s drag-wake check so Finder drags reliably wake 30Hz tracking even when global mouse monitors are suppressed.
        dragWakeTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkDragWakeAndIdleServices()
            }
        }
    }

    private func ensurePointerTimerRunning() {
        guard pointerTimer == nil else { return }
        pointerTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.evaluatePointer()
            }
        }
    }

    private func stopPointerTimer() {
        pointerTimer?.invalidate()
        pointerTimer = nil
    }

    private func checkDragWakeAndIdleServices() {
        let isMouseDown = NSEvent.pressedMouseButtons != 0
        if evaluateExternalFileDrag(isMouseDown: isMouseDown) {
            ensurePointerTimerRunning()
            evaluatePointer()
            return
        }

        if viewModel.isExpanded || isDragTargeted || didAutoExpandForDrag {
            ensurePointerTimerRunning()
            evaluatePointer()
            return
        }

        // Periodically refresh occlusion / fullscreen state every 1.0s when idle and unlocked.
        if !viewModel.screenLocked {
            let now = Date()
            if now.timeIntervalSince(lastFullscreenCheckAt) >= 1.0 || now.timeIntervalSince(lastOcclusionCheckAt) >= 1.0 {
                evaluatePointer()
            }
        }
    }

    private func scheduleOLEDStepTimerIfNeeded() {
        oledStepTimer?.invalidate()
        oledStepTimer = nil
        guard viewModel.settings.oledPixelShiftEnabled,
              !viewModel.isExpanded,
              !isOccluded
        else { return }

        let elapsed = Date().timeIntervalSince(oledShiftOriginDate)
        let wait = OLEDPixelShiftCalculator.untilNextStep(elapsed: elapsed)
        oledStepTimer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.ensurePointerTimerRunning()
                self.evaluatePointer()
                self.scheduleOLEDStepTimerIfNeeded()
            }
        }
    }

    // MARK: - Trackpad Two-Finger Swipe

    private func handleScrollWheel(_ event: NSEvent) {
        guard viewModel.settings.trackpadSwipeEnabled, !viewModel.isEditingInput else { return }

        let dockEdge = viewModel.settings.dockEdge
        let canvasSize = Self.canvasSize(for: dockEdge)
        let localPt = canvasPoint(fromScreenPoint: NSEvent.mouseLocation, canvasSize: canvasSize)
        let activeSize = viewModel.currentVisualSize
        let edgeOffset = currentEdgeOffset(for: dockEdge)

        let interactiveRect = IslandHitGeometry.interactiveRect(
            canvasSize: canvasSize,
            activeSize: activeSize,
            edgeOffset: edgeOffset,
            dockEdge: dockEdge,
            isExpanded: viewModel.isExpanded,
            isFileDrag: false
        )
        guard interactiveRect.contains(localPt) else { return }

        let phase: TrackpadSwipePhase
        switch event.phase {
        case .began:
            phase = .began
        case .ended:
            phase = .ended
        case .cancelled, .mayBegin:
            phase = .cancelled
        default:
            phase = .changed
        }

        let isMomentum = event.momentumPhase != []
        let hasModifiers = !event.modifierFlags.intersection([.shift, .command, .option, .control]).isEmpty

        let panelTopY: CGFloat
        if dockEdge == .top {
            panelTopY = edgeOffset
        } else {
            panelTopY = canvasSize.height / 2.0 - activeSize.height / 2.0
        }
        let headerHeight: CGFloat = (dockEdge == .top && viewModel.hasHardwareNotch && viewModel.settings.form == .notch)
            ? max(44, viewModel.hardwareNotchHeight + 8)
            : 44
        let inTopHeaderBar = viewModel.isExpanded
            && localPt.y >= panelTopY
            && localPt.y <= panelTopY + headerHeight

        let inHorizontalScrollRegion: Bool
        if let customRects = horizontalScrollRectsProvider?(),
           customRects.contains(where: { $0.contains(localPt) }) {
            inHorizontalScrollRegion = true
        } else if viewModel.isExpanded && viewModel.currentPage == .shelf && viewModel.shelfSubTab == 0 && !viewModel.shelfItems.isEmpty {
            inHorizontalScrollRegion = localPt.y > panelTopY + headerHeight + 24
        } else if viewModel.isExpanded && viewModel.currentPage == .timeIsland {
            inHorizontalScrollRegion = localPt.y >= panelTopY + headerHeight && localPt.y <= panelTopY + headerHeight + 62
        } else {
            inHorizontalScrollRegion = false
        }

        let action = swipeStateMachine.handleScroll(
            deltaX: event.scrollingDeltaX,
            deltaY: event.scrollingDeltaY,
            phase: phase,
            isMomentum: isMomentum,
            timestamp: event.timestamp,
            isExpanded: viewModel.isExpanded,
            inHorizontalScrollRegion: inHorizontalScrollRegion,
            inTopHeaderBar: inTopHeaderBar,
            hasModifiers: hasModifiers
        )

        switch action {
        case .none:
            break
        case .flipPage(let delta):
            if delta > 0 {
                viewModel.nextPage()
            } else if delta < 0 {
                viewModel.previousPage()
            }
        case .expand:
            if !viewModel.isExpanded {
                viewModel.expand()
            }
        case .collapse:
            if viewModel.isExpanded {
                viewModel.isPinnedOpen = false
                viewModel.collapse()
            }
        }
    }

    // MARK: - Pointer, Occlusion, Fullscreen & OLED Shift Evaluation

    private func evaluatePointer(forceMouseUp: Bool = false) {
        let mouse = NSEvent.mouseLocation
        let dockEdge = viewModel.settings.dockEdge

        // Follow cursor across displays cleanly while collapsed
        if viewModel.settings.displayName == "__follow_mouse__",
           !viewModel.isExpanded,
           !viewModel.isPinnedOpen,
           let underMouse = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
           underMouse.localizedName != activeScreenName {
            repositionOnScreen()
        }

        let scale = currentScale()
        let canvasSize = Self.canvasSize(for: dockEdge)
        let rawLocalPt = canvasPoint(fromScreenPoint: mouse, canvasSize: canvasSize)
        let localPt = CGPoint(
            x: rawLocalPt.x - currentPixelShift.x,
            y: rawLocalPt.y - currentPixelShift.y
        )

        viewModel.updatePointer(localPoint: localPt, canvasWidth: canvasSize.width)

        let activeSize = viewModel.currentVisualSize
        let edgeOffset = currentEdgeOffset(for: dockEdge)
        let notchActive = (dockEdge == .top) && viewModel.hasHardwareNotch && (viewModel.settings.form == .notch)

        let isMouseDown = !forceMouseUp && (NSEvent.pressedMouseButtons != 0)
        let isFileDrag = evaluateExternalFileDrag(isMouseDown: isMouseDown)

        let interactiveRect = IslandHitGeometry.interactiveRect(
            canvasSize: canvasSize,
            activeSize: activeSize,
            edgeOffset: edgeOffset,
            dockEdge: dockEdge,
            isExpanded: viewModel.isExpanded,
            isFileDrag: isFileDrag
        )
        let isEffectiveMinimal = (viewModel.settings.minimalMode || isOccluded) && viewModel.activeToast == nil
        let hoverExpandRect = IslandHitGeometry.collapsedHoverExpandRect(
            canvasSize: canvasSize,
            activeSize: activeSize,
            edgeOffset: edgeOffset,
            dockEdge: dockEdge,
            hasHardwareNotch: notchActive,
            hardwareNotchHeight: viewModel.hardwareNotchHeight,
            isNotchForm: viewModel.settings.form == .notch,
            hasActiveToast: viewModel.activeToast != nil,
            isMinimal: isEffectiveMinimal
        )

        let isInsideInteractive = interactiveRect.contains(localPt)
        let isInsideHoverExpand = !hoverExpandRect.isNull && hoverExpandRect.contains(localPt)
        let isNearIsland = interactiveRect.insetBy(dx: -44, dy: -44).contains(localPt)
        let isPeekingEdge = IslandHitGeometry.isInFullscreenEdgePeek(
            localPoint: rawLocalPt,
            canvasSize: canvasSize,
            dockEdge: dockEdge
        )

        // Throttled 1.0s fullscreen & window occlusion checks (skipped completely when screenLocked == true)
        let now = Date()
        if !viewModel.screenLocked {
            if now.timeIntervalSince(lastFullscreenCheckAt) >= 1.0 {
                lastFullscreenCheckAt = now
                if viewModel.settings.autoHideInFullscreen, let screen = preferredScreen() {
                    viewModel.isFullscreenActive = FullscreenDetector.isFullscreenActive(on: screen)
                } else {
                    viewModel.isFullscreenActive = false
                }
            }

            if now.timeIntervalSince(lastOcclusionCheckAt) >= 1.0 {
                lastOcclusionCheckAt = now
                if viewModel.settings.autoAvoidOccludingApps && !viewModel.isExpanded,
                   let screen = preferredScreen() {
                    let scaledCollapsed = CGSize(
                        width: activeSize.width * scale,
                        height: activeSize.height * scale
                    )
                    let islandAppKitRect = WindowOcclusionService.collapsedIslandAppKitRect(
                        on: screen,
                        dockEdge: dockEdge,
                        collapsedSize: scaledCollapsed,
                        horizontalOffset: dockEdge == .top ? CGFloat(viewModel.settings.horizontalOffset) : 0,
                        edgeOffset: edgeOffset * scale
                    )
                    let occluded = WindowOcclusionService.isIslandOccluded(
                        on: screen,
                        islandAppKitRect: islandAppKitRect,
                        avoidBrowsers: viewModel.settings.avoidBrowsers,
                        customBundleIDs: viewModel.settings.avoidAppBundleIDs
                    )
                    setOccluded(occluded)
                } else {
                    setOccluded(false)
                }
            }
        }

        // OLED Pixel Shift: active only when enabled, collapsed, not dragging, not editing, not occluded, not faded
        let shouldShift = viewModel.settings.oledPixelShiftEnabled
            && OLEDPixelShiftCalculator.shouldMove(
                isExpanded: viewModel.isExpanded,
                isDragging: isFileDrag || isMouseDown || isDragTargeted,
                isEditing: viewModel.isEditingInput
            )
            && !isOccluded
            && !isFadedForFullscreen

        let targetShift = shouldShift
            ? OLEDPixelShiftCalculator.shift(
                enabled: true,
                dockEdge: dockEdge,
                elapsed: now.timeIntervalSince(oledShiftOriginDate)
            )
            : .zero

        if currentPixelShift != targetShift {
            currentPixelShift = OLEDPixelShiftCalculator.toward(current: currentPixelShift, target: targetShift)
            applyPixelShiftFrame()
        }

        let shouldHide = viewModel.settings.autoHideInFullscreen
            && viewModel.isFullscreenActive
            && !viewModel.isExpanded
            && !viewModel.isPinnedOpen
            && !isPeekingEdge
            && !isFileDrag

        let clickThroughActive = viewModel.settings.clickThroughEnabled
            && !viewModel.isExpanded
            && !isFileDrag
        let desiredAlpha: CGFloat = shouldHide ? 0.0 : (clickThroughActive ? 0.62 : 1.0)

        if shouldHide != isFadedForFullscreen || abs(panel.alphaValue - desiredAlpha) > 0.02 {
            isFadedForFullscreen = shouldHide
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if reduceMotion {
                panel.alphaValue = desiredAlpha
            } else {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.20
                    panel.animator().alphaValue = desiredAlpha
                }
            }
        }

        if shouldHide || clickThroughActive {
            cancelHoverEnter()
            if lastHitState || !panel.ignoresMouseEvents {
                lastHitState = false
                panel.ignoresMouseEvents = true
            }
            viewModel.isHoveringIsland = false
            updatePointerTimerState(
                isInsideInteractive: false,
                isInsideHoverExpand: false,
                isNearIsland: isNearIsland,
                isFileDrag: isFileDrag,
                isPeekingEdge: isPeekingEdge,
                targetShift: targetShift
            )
            return
        }

        // Handle file-drag tracking state & auto-reveal / drag-exit collapse
        if isFileDrag {
            if isInsideInteractive {
                handleFileDragEntered()
            } else if isDragTargeted || didAutoExpandForDrag {
                handleFileDragExitedWithoutDrop()
            }
        } else if isDragTargeted || didAutoExpandForDrag {
            handleFileDragExitedWithoutDrop()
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
                guard !viewModel.isPinnedOpen, !viewModel.isEditingInput, !didAutoExpandForDrag else {
                    updatePointerTimerState(
                        isInsideInteractive: isInsideInteractive,
                        isInsideHoverExpand: isInsideHoverExpand,
                        isNearIsland: isNearIsland,
                        isFileDrag: isFileDrag,
                        isPeekingEdge: isPeekingEdge,
                        targetShift: targetShift
                    )
                    return
                }
                if hoverLeaveTimer == nil {
                    hoverLeaveTimer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: false) { [weak self] _ in
                        Task { @MainActor in
                            guard let self else { return }
                            self.hoverLeaveTimer = nil
                            if !self.viewModel.isHoveringIsland
                                && !self.viewModel.isPinnedOpen
                                && !self.viewModel.isEditingInput
                                && !self.didAutoExpandForDrag {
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
                    let delay = isFileDrag ? 0.04 : max(0.04, min(0.6, viewModel.settings.hoverExpandDelay))
                    hoverEnterTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                        Task { @MainActor in
                            guard let self else { return }
                            self.hoverEnterTimer = nil
                            guard !self.viewModel.isExpanded else { return }
                            let stillMouseDown = NSEvent.pressedMouseButtons != 0
                            let stillFileDrag = self.evaluateExternalFileDrag(isMouseDown: stillMouseDown)
                            if stillMouseDown && !stillFileDrag { return }
                            if stillFileDrag {
                                self.handleFileDragEntered()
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

        updatePointerTimerState(
            isInsideInteractive: isInsideInteractive,
            isInsideHoverExpand: isInsideHoverExpand,
            isNearIsland: isNearIsland,
            isFileDrag: isFileDrag,
            isPeekingEdge: isPeekingEdge,
            targetShift: targetShift
        )
    }

    private func updatePointerTimerState(
        isInsideInteractive: Bool,
        isInsideHoverExpand: Bool,
        isNearIsland: Bool,
        isFileDrag: Bool,
        isPeekingEdge: Bool,
        targetShift: CGPoint
    ) {
        let needsActiveTracking = viewModel.isExpanded
            || viewModel.isHoveringIsland
            || viewModel.isEditingInput
            || isInsideInteractive
            || isInsideHoverExpand
            || isNearIsland
            || isFileDrag
            || isDragTargeted
            || didAutoExpandForDrag
            || isPeekingEdge
            || currentPixelShift != targetShift

        if needsActiveTracking {
            ensurePointerTimerRunning()
        } else {
            stopPointerTimer()
        }
    }

    // MARK: - Helpers

    private func currentScale() -> CGFloat {
        let canvas = Self.canvasSize(for: viewModel.settings.dockEdge)
        let screenVisible = preferredScreen()?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        return ScreenFitScaleCalculator.clampedScale(
            requestedScale: viewModel.settings.scale,
            canvasSize: canvas,
            screenVisibleSize: screenVisible
        )
    }

    private func currentEdgeOffset(for dockEdge: IslandDockEdge) -> CGFloat {
        switch dockEdge {
        case .top:
            return viewModel.settings.form == .capsule
                ? (viewModel.hasHardwareNotch ? viewModel.hardwareNotchHeight + 6 : 6)
                : 0
        case .left, .right:
            return viewModel.settings.form == .capsule ? 6 : 0
        }
    }

    private func canvasPoint(fromScreenPoint screenPt: NSPoint, canvasSize: CGSize) -> CGPoint {
        let frame = panel.frame
        let scale = currentScale()
        let localX = (screenPt.x - frame.minX) / scale
        let localY = (frame.maxY - screenPt.y) / scale
        return CGPoint(x: localX, y: localY)
    }

    private func applyPixelShiftFrame() {
        let scale = currentScale()
        let bounds = containerView.bounds
        hostingView.frame = NSRect(
            x: currentPixelShift.x * scale,
            y: -currentPixelShift.y * scale,
            width: bounds.width,
            height: bounds.height
        )
    }

    private func setOccluded(_ occluded: Bool) {
        guard isOccluded != occluded else { return }
        isOccluded = occluded
        onOcclusionChanged?(occluded)
        scheduleOLEDStepTimerIfNeeded()
    }

    private func setDragTargeted(_ targeted: Bool) {
        guard isDragTargeted != targeted else { return }
        isDragTargeted = targeted
        onDragTargetChanged?(targeted)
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

    private func cancelHoverEnter() {
        hoverEnterTimer?.invalidate()
        hoverEnterTimer = nil
    }
}
