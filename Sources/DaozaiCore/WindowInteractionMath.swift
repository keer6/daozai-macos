import Foundation
import CoreGraphics

// MARK: - OLED Pixel Shift Calculator

public enum OLEDPixelShiftCalculator {
    public static let maxShift: Int = 3
    public static let stepSeconds: TimeInterval = 45
    public static let cycleSteps: Int = maxShift * 4

    /// Symmetric triangular walk `0 -> 1 -> 2 -> 3 -> 2 -> 1 -> 0 -> -1 -> -2 -> -3 -> -2 -> -1 -> 0` over 12 steps.
    public static func offset(elapsed: TimeInterval) -> Int {
        guard maxShift > 0 else { return 0 }
        let safeElapsed = max(0, elapsed)
        let period = cycleSteps
        let step = Int(floor(safeElapsed / stepSeconds))
        let phase = ((step % period) + period) % period
        if phase <= maxShift {
            return phase
        } else if phase <= maxShift * 3 {
            return maxShift * 2 - phase
        } else {
            return phase - period
        }
    }

    /// Applies pixel shift strictly along the non-docked axis so the edge-flush seam never cracks open.
    public static func shift(enabled: Bool, dockEdge: IslandDockEdge, elapsed: TimeInterval) -> CGPoint {
        guard enabled else { return .zero }
        let px = CGFloat(offset(elapsed: elapsed))
        if dockEdge.isSide {
            return CGPoint(x: 0, y: px)
        } else {
            return CGPoint(x: px, y: 0)
        }
    }

    /// Converges toward target by at most 1pt per axis per frame so expanding/un-shifting never snaps abruptly.
    public static func toward(current: CGPoint, target: CGPoint) -> CGPoint {
        func step(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
            let delta = max(-1, min(1, to - from))
            return from + delta
        }
        return CGPoint(x: step(current.x, target.x), y: step(current.y, target.y))
    }

    public static func shouldMove(isExpanded: Bool, isDragging: Bool, isEditing: Bool) -> Bool {
        !isExpanded && !isDragging && !isEditing
    }

    public static func untilNextStep(elapsed: TimeInterval) -> TimeInterval {
        let safeElapsed = max(0, elapsed)
        let remainder = safeElapsed.truncatingRemainder(dividingBy: stepSeconds)
        let left = stepSeconds - remainder
        return min(stepSeconds, max(0.150, left))
    }
}

// MARK: - Trackpad Two-Finger Swipe State Machine

public enum TrackpadSwipePhase: Equatable, Sendable {
    case began
    case changed
    case ended
    case cancelled
}

public enum TrackpadSwipeAction: Equatable, Sendable {
    case none
    case flipPage(delta: Int)
    case expand
    case collapse
}

public struct TrackpadSwipeStateMachine: Sendable {
    public static let sessionTimeout: TimeInterval = 0.300
    public static let horizontalThreshold: CGFloat = 80
    public static let verticalThreshold: CGFloat = 60
    public static let axisRatio: CGFloat = 1.5
    public static let inertiaDecayDelta: CGFloat = 3.0
    public static let inertiaDecayRatio: CGFloat = 0.20

    private var accumulatedX: CGFloat = 0
    private var accumulatedY: CGFloat = 0
    private var peakDelta: CGFloat = 0
    private var lastEventTimestamp: TimeInterval?
    private var lockedOutForSession: Bool = false
    private var sawInertiaDecay: Bool = false

    public init() {}

    public mutating func reset() {
        accumulatedX = 0
        accumulatedY = 0
        peakDelta = 0
        lastEventTimestamp = nil
        lockedOutForSession = false
        sawInertiaDecay = false
    }

    /// Processes a trackpad two-finger scroll event and returns at most one gesture action per swipe session.
    /// - Parameters:
    ///   - deltaX: Horizontal scroll delta (`< 0` = swipe left / next page, `> 0` = swipe right / previous page).
    ///   - deltaY: Vertical scroll delta (`> 0` = pull down / expand, `< 0` = push up / collapse).
    ///   - phase: Direct touch phase.
    ///   - isMomentum: True during macOS trackpad inertia coasting (`NSEvent.momentumPhase != []`).
    ///   - timestamp: Monotonic event timestamp in seconds.
    ///   - isExpanded: Whether the island is currently expanded.
    ///   - inHorizontalScrollRegion: True when pointer rests inside an inner horizontal scroller (Shelf strip, Time Island timeline).
    ///   - inTopHeaderBar: True when pointer is inside the expanded panel's top header bar (vertical collapse only triggers here).
    ///   - hasModifiers: True if Shift/Command/Option/Control are held.
    public mutating func handleScroll(
        deltaX: CGFloat,
        deltaY: CGFloat,
        phase: TrackpadSwipePhase,
        isMomentum: Bool,
        timestamp: TimeInterval,
        isExpanded: Bool,
        inHorizontalScrollRegion: Bool = false,
        inTopHeaderBar: Bool = false,
        hasModifiers: Bool = false
    ) -> TrackpadSwipeAction {
        if hasModifiers || phase == .cancelled {
            reset()
            return .none
        }

        if let last = lastEventTimestamp, (timestamp - last) > Self.sessionTimeout {
            reset()
        }
        if phase == .began && !isMomentum {
            reset()
        }
        lastEventTimestamp = timestamp

        let instantMag = max(abs(deltaX), abs(deltaY))

        if isMomentum {
            if lockedOutForSession {
                if instantMag < Self.inertiaDecayDelta || (peakDelta > 0 && instantMag < peakDelta * Self.inertiaDecayRatio) {
                    sawInertiaDecay = true
                }
                return .none
            }
            // Do not start or trigger gestures purely from momentum coasting
            return .none
        }

        if lockedOutForSession {
            // Unlock only after momentum/finger velocity decayed and user starts re-accelerating intentionally
            if sawInertiaDecay && instantMag > Self.inertiaDecayDelta * 2.0 {
                reset()
                lastEventTimestamp = timestamp
            } else {
                if instantMag < Self.inertiaDecayDelta || (peakDelta > 0 && instantMag < peakDelta * Self.inertiaDecayRatio) {
                    sawInertiaDecay = true
                }
                return .none
            }
        }

        if phase == .ended {
            accumulatedX = 0
            accumulatedY = 0
            return .none
        }

        accumulatedX += deltaX
        accumulatedY += deltaY
        peakDelta = max(peakDelta, instantMag)

        let absX = abs(accumulatedX)
        let absY = abs(accumulatedY)

        // 1. Horizontal page flip (only when expanded and not over an inner horizontal scroll view)
        if isExpanded && !inHorizontalScrollRegion {
            if absX >= Self.horizontalThreshold && absX >= absY * Self.axisRatio {
                let pageDelta = accumulatedX < 0 ? 1 : -1
                lockedOutForSession = true
                sawInertiaDecay = false
                accumulatedX = 0
                accumulatedY = 0
                return .flipPage(delta: pageDelta)
            }
        }

        // 2. Vertical expand on collapsed island
        if !isExpanded {
            if absY >= Self.verticalThreshold && absY >= absX * Self.axisRatio && accumulatedY > 0 {
                lockedOutForSession = true
                sawInertiaDecay = false
                accumulatedX = 0
                accumulatedY = 0
                return .expand
            }
        }

        // 3. Vertical collapse strictly when pointer is inside the expanded top header bar
        if isExpanded && inTopHeaderBar {
            if absY >= Self.verticalThreshold && absY >= absX * Self.axisRatio && accumulatedY < 0 {
                lockedOutForSession = true
                sawInertiaDecay = false
                accumulatedX = 0
                accumulatedY = 0
                return .collapse
            }
        }

        return .none
    }
}

// MARK: - Collapsed Wing Overflow Layout

public struct CollapsedWingItem: Equatable, Sendable {
    public let id: String
    public let length: CGFloat
    public let priority: Int

    public init(id: String, length: CGFloat, priority: Int) {
        self.id = id
        self.length = length
        self.priority = priority
    }
}

public struct CollapsedWingOverflowResult: Equatable, Sendable {
    public let visibleIDs: [String]
    public let overflowCount: Int
    public let usedLength: CGFloat

    public init(visibleIDs: [String], overflowCount: Int, usedLength: CGFloat) {
        self.visibleIDs = visibleIDs
        self.overflowCount = overflowCount
        self.usedLength = usedLength
    }
}

public enum CollapsedWingOverflowLayout {
    /// Deterministic overflow calculation for narrow MacBook notch wings or vertical side pills.
    /// Drops lowest-priority items (breaking ties from right/end to left/start) until remaining items
    /// plus a `+N` badge fit within `maxAvailableLength`.
    public static func layout(
        items: [CollapsedWingItem],
        maxAvailableLength: CGFloat,
        spacing: CGFloat = 6,
        overflowBadgeLength: CGFloat = 28
    ) -> CollapsedWingOverflowResult {
        guard !items.isEmpty else {
            return CollapsedWingOverflowResult(visibleIDs: [], overflowCount: 0, usedLength: 0)
        }

        func totalLength(for keptIndices: [Int], overflowCount: Int) -> CGFloat {
            let itemSum = keptIndices.reduce(CGFloat(0)) { $0 + items[$1].length }
            let count = keptIndices.count + (overflowCount > 0 ? 1 : 0)
            let gaps = count > 1 ? CGFloat(count - 1) * spacing : 0
            let badge = overflowCount > 0 ? overflowBadgeLength : 0
            return itemSum + gaps + badge
        }

        var keptIndices = Array(items.indices)
        let fullLen = totalLength(for: keptIndices, overflowCount: 0)
        if fullLen <= maxAvailableLength {
            return CollapsedWingOverflowResult(
                visibleIDs: keptIndices.map { items[$0].id },
                overflowCount: 0,
                usedLength: fullLen
            )
        }

        // Drop lowest-priority items first; on tie, drop from the trailing end.
        let dropOrder = items.indices.sorted { lhs, rhs in
            if items[lhs].priority != items[rhs].priority {
                return items[lhs].priority < items[rhs].priority
            }
            return lhs > rhs
        }

        var dropped = Set<Int>()
        for idx in dropOrder {
            dropped.insert(idx)
            keptIndices = items.indices.filter { !dropped.contains($0) }
            let len = totalLength(for: keptIndices, overflowCount: dropped.count)
            if len <= maxAvailableLength || keptIndices.isEmpty {
                return CollapsedWingOverflowResult(
                    visibleIDs: keptIndices.map { items[$0].id },
                    overflowCount: dropped.count,
                    usedLength: len
                )
            }
        }

        return CollapsedWingOverflowResult(
            visibleIDs: [],
            overflowCount: items.count,
            usedLength: overflowBadgeLength
        )
    }
}

// MARK: - Multi-Edge Island Hit Geometry

public extension IslandHitGeometry {
    /// Edge-aware interactive hit rect.
    /// - When `isExpanded == false && isFileDrag == false`, retains zero overhang on all edges.
    /// - When `isExpanded == false && isFileDrag == true`, expands a `44pt` capture band along the docked edge.
    static func interactiveRect(
        canvasSize: CGSize,
        activeSize: CGSize,
        edgeOffset: CGFloat,
        dockEdge: IslandDockEdge,
        isExpanded: Bool,
        isFileDrag: Bool = false
    ) -> CGRect {
        if dockEdge == .top {
            if isExpanded {
                return interactiveRect(
                    canvasWidth: canvasSize.width,
                    activeSize: activeSize,
                    topOffset: edgeOffset,
                    isExpanded: true
                )
            } else if isFileDrag {
                let padX: CGFloat = 12
                let width = activeSize.width + padX * 2
                let height = max(max(0, edgeOffset) + activeSize.height, 44)
                return CGRect(
                    x: canvasSize.width / 2.0 - width / 2.0,
                    y: 0,
                    width: width,
                    height: height
                )
            } else {
                return interactiveRect(
                    canvasWidth: canvasSize.width,
                    activeSize: activeSize,
                    topOffset: edgeOffset,
                    isExpanded: false
                )
            }
        }

        let centerY = canvasSize.height / 2.0
        if isExpanded {
            let padX: CGFloat = 10
            let padY: CGFloat = 10
            let width = activeSize.width + padX
            let height = activeSize.height + padY * 2
            let x: CGFloat = (dockEdge == .left)
                ? max(0, edgeOffset - 2)
                : (canvasSize.width - max(0, edgeOffset - 2) - width)
            return CGRect(x: x, y: centerY - height / 2.0, width: width, height: height)
        } else if isFileDrag {
            let padY: CGFloat = 12
            let height = activeSize.height + padY * 2
            let width = max(max(0, edgeOffset) + activeSize.width, 44)
            let x: CGFloat = (dockEdge == .left) ? 0 : (canvasSize.width - width)
            return CGRect(x: x, y: centerY - height / 2.0, width: width, height: height)
        } else {
            let x: CGFloat = (dockEdge == .left)
                ? max(0, edgeOffset)
                : (canvasSize.width - max(0, edgeOffset) - activeSize.width)
            return CGRect(
                x: x,
                y: centerY - activeSize.height / 2.0,
                width: activeSize.width,
                height: activeSize.height
            )
        }
    }

    /// Edge-aware strict hover-to-expand rect while collapsed.
    /// When `isMinimal == true`, widens the tiny 14pt strip gently to 24pt along the docked edge so waking feels effortless.
    static func collapsedHoverExpandRect(
        canvasSize: CGSize,
        activeSize: CGSize,
        edgeOffset: CGFloat,
        dockEdge: IslandDockEdge,
        hasHardwareNotch: Bool,
        hardwareNotchHeight: CGFloat,
        isNotchForm: Bool,
        hasActiveToast: Bool,
        isMinimal: Bool = false
    ) -> CGRect {
        guard !hasActiveToast else { return .null }
        if dockEdge == .top {
            if isMinimal && !(hasHardwareNotch && isNotchForm) {
                let width = max(84, activeSize.width + 20)
                let height = max(24, max(0, edgeOffset) + activeSize.height + 6)
                return CGRect(
                    x: canvasSize.width / 2.0 - width / 2.0,
                    y: 0,
                    width: width,
                    height: height
                )
            }
            return collapsedHoverExpandRect(
                canvasWidth: canvasSize.width,
                activeSize: activeSize,
                topOffset: edgeOffset,
                hasHardwareNotch: hasHardwareNotch,
                hardwareNotchHeight: hardwareNotchHeight,
                isNotchForm: isNotchForm,
                hasActiveToast: hasActiveToast
            )
        }

        let insetY: CGFloat = isMinimal ? -10 : 4
        let height = max(isMinimal ? 76 : 44, activeSize.height - insetY * 2)
        let width = max(0, edgeOffset) + (isMinimal ? max(24, activeSize.width + 8) : min(activeSize.width, 36))
        let centerY = canvasSize.height / 2.0
        let x: CGFloat = (dockEdge == .left) ? 0 : (canvasSize.width - width)
        return CGRect(x: x, y: centerY - height / 2.0, width: width, height: height)
    }

    /// Edge-peek strip for temporarily revealing the island when auto-hidden in fullscreen.
    static func isInFullscreenEdgePeek(
        localPoint: CGPoint,
        canvasSize: CGSize,
        dockEdge: IslandDockEdge
    ) -> Bool {
        switch dockEdge {
        case .top:
            return localPoint.y >= 0
                && localPoint.y <= 4
                && abs(localPoint.x - canvasSize.width / 2.0) <= 110
        case .left:
            return localPoint.x >= 0
                && localPoint.x <= 4
                && abs(localPoint.y - canvasSize.height / 2.0) <= 110
        case .right:
            return localPoint.x >= canvasSize.width - 4
                && localPoint.x <= canvasSize.width
                && abs(localPoint.y - canvasSize.height / 2.0) <= 110
        }
    }
}

// MARK: - Window Occlusion Math

public enum WindowOcclusionMath {
    public static let knownBrowserBundleIDs: Set<String> = [
        "com.apple.Safari",
        "com.google.Chrome",
        "com.google.Chrome.canary",
        "org.mozilla.firefox",
        "com.microsoft.edgemac",
        "company.thebrowser.Browser", // Arc
        "company.thebrowser.dia",     // Dia
        "com.brave.Browser",
        "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera",
        "com.kagi.kagimacOS",         // Orion
        "app.zen-browser.zen",        // Zen
        "ai.perplexity.comet"         // Comet
    ]

    public static let systemIgnoredBundleIDs: Set<String> = [
        "com.apple.dock",
        "com.apple.WindowManager",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui"
    ]

    /// Converts Quartz global top-left `kCGWindowBounds` into AppKit global bottom-left coordinates.
    public static func quartzToAppKitRect(_ cgBounds: CGRect, primaryScreenMaxY: CGFloat) -> CGRect {
        CGRect(
            x: cgBounds.minX,
            y: primaryScreenMaxY - cgBounds.maxY,
            width: cgBounds.width,
            height: cgBounds.height
        )
    }

    public static func shouldConsiderWindow(
        ownerPID: Int32,
        selfPID: Int32,
        layer: Int,
        alpha: Double,
        isOnScreen: Bool,
        bundleID: String?,
        avoidBrowsers: Bool,
        customBundleIDs: [String]
    ) -> Bool {
        guard ownerPID != selfPID,
              layer == 0,
              alpha > 0,
              isOnScreen,
              let bundleID, !bundleID.isEmpty,
              !systemIgnoredBundleIDs.contains(bundleID)
        else {
            return false
        }
        if avoidBrowsers && knownBrowserBundleIDs.contains(bundleID) {
            return true
        }
        return customBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public static func isIslandOccluded(
        islandAppKitRect: CGRect,
        candidateWindowAppKitRects: [CGRect]
    ) -> Bool {
        guard !islandAppKitRect.isNull, !islandAppKitRect.isEmpty else { return false }
        return candidateWindowAppKitRects.contains { rect in
            let inter = islandAppKitRect.intersection(rect)
            return !inter.isNull && inter.width > 1 && inter.height > 1
        }
    }
}

// MARK: - Shelf Batch Processing Math

public struct ShelfStitchLayout: Equatable, Sendable {
    public let targetWidth: Int
    public let totalHeight: Int
    public let scaledHeights: [Int]

    public init(targetWidth: Int, totalHeight: Int, scaledHeights: [Int]) {
        self.targetWidth = targetWidth
        self.totalHeight = totalHeight
        self.scaledHeights = scaledHeights
    }
}

public enum ShelfBatchMath {
    public static let maxImageFileBytes: Int64 = 64 * 1024 * 1024
    public static let maxImagePixels: Int64 = 24_000_000
    public static let maxImageWidth: Int = 16_384
    public static let maxImageHeight: Int = 32_768
    public static let maxStitchWidth: Int = 1_440

    /// Collision-safe filename deduplicator for ZIP staging and export naming (`name.ext`, `name (2).ext`, ...).
    public static func deduplicatedFilename(_ rawName: String, usedLowercasedNames: inout Set<String>) -> String {
        let baseName = URL(fileURLWithPath: rawName).lastPathComponent
        let cleanName = baseName.isEmpty ? "file" : baseName

        let url = URL(fileURLWithPath: cleanName)
        let ext = url.pathExtension
        let stem = ext.isEmpty ? cleanName : String(cleanName.dropLast(ext.count + 1))

        for n in 1... {
            let candidate: String
            if n == 1 {
                candidate = cleanName
            } else if ext.isEmpty {
                candidate = "\(stem) (\(n))"
            } else {
                candidate = "\(stem) (\(n)).\(ext)"
            }
            if usedLowercasedNames.insert(candidate.lowercased()).inserted {
                return candidate
            }
        }
        return cleanName
    }

    public static func validateImageBounds(fileBytes: Int64, width: Int, height: Int) -> Bool {
        guard fileBytes > 0, fileBytes <= maxImageFileBytes,
              width > 0, width <= maxImageWidth,
              height > 0, height <= maxImageHeight
        else {
            return false
        }
        let (pixels, overflow) = Int64(width).multipliedReportingOverflow(by: Int64(height))
        return !overflow && pixels <= maxImagePixels
    }

    public static func computeVerticalStitchLayout(
        imageSizes: [(width: Int, height: Int)],
        maxWidth: Int = maxStitchWidth,
        maxHeight: Int = maxImageHeight,
        maxTotalPixels: Int64 = maxImagePixels
    ) -> ShelfStitchLayout? {
        guard let first = imageSizes.first, first.width > 0, first.height > 0 else {
            return nil
        }
        let targetWidth = min(first.width, maxWidth)
        guard targetWidth > 0 else { return nil }

        var heights: [Int] = []
        var totalHeight = 0
        for size in imageSizes {
            guard size.width > 0, size.height > 0 else { return nil }
            let scaledH = max(1, (size.height * targetWidth + size.width / 2) / size.width)
            totalHeight += scaledH
            let (totalPx, overflow) = Int64(targetWidth).multipliedReportingOverflow(by: Int64(totalHeight))
            if totalHeight > maxHeight || overflow || totalPx > maxTotalPixels {
                return nil
            }
            heights.append(scaledH)
        }
        return ShelfStitchLayout(targetWidth: targetWidth, totalHeight: totalHeight, scaledHeights: heights)
    }
}

// MARK: - File Drag Session Tracker

/// Distinguishes genuine external file drags (where macOS increments `NSPasteboard(name: .drag).changeCount`
/// while the mouse button is held down outside the app) from stale `.drag` pasteboard contents left behind
/// by past drags elsewhere in macOS, as well as normal clicks or drag-outs originating inside Daozai itself.
public struct FileDragSessionTracker: Equatable, Sendable {
    public private(set) var lastObservedChangeCount: Int
    public private(set) var isExternalFileDragActive: Bool = false
    public private(set) var startedInsideApp: Bool = false

    public init(initialChangeCount: Int) {
        self.lastObservedChangeCount = initialChangeCount
    }

    /// Marks a `.leftMouseDown` that originated inside Daozai so clicking UI controls
    /// (such as page switch arrows/dots) or dragging a file out of Shelf never triggers incoming Shelf capture.
    public mutating func markLocalMouseDown(dragChangeCount: Int) {
        startedInsideApp = true
        isExternalFileDragActive = false
        lastObservedChangeCount = dragChangeCount
    }

    /// Immediately clears active drag/click state upon `.leftMouseUp` or drop completion.
    public mutating func markMouseUp(dragChangeCount: Int) {
        isExternalFileDragActive = false
        startedInsideApp = false
        lastObservedChangeCount = dragChangeCount
    }

    /// Marks an external file drag confirmed by AppKit's `NSDraggingDestination` (`draggingSource == nil`).
    public mutating func markExternalDragEntered(dragChangeCount: Int) {
        lastObservedChangeCount = dragChangeCount
        if !startedInsideApp {
            isExternalFileDragActive = true
        }
    }

    /// Evaluates whether an external file drag is actively in progress.
    /// Never activates merely because `isMouseDown && pasteboardHasFileURLs` when `dragChangeCount`
    /// has not incremented since the previous observation.
    @discardableResult
    public mutating func evaluate(
        isMouseDown: Bool,
        dragChangeCount: Int,
        pasteboardHasFileURLs: Bool
    ) -> Bool {
        guard isMouseDown else {
            isExternalFileDragActive = false
            startedInsideApp = false
            lastObservedChangeCount = dragChangeCount
            return false
        }

        if dragChangeCount != lastObservedChangeCount {
            lastObservedChangeCount = dragChangeCount
            if !startedInsideApp && pasteboardHasFileURLs {
                isExternalFileDragActive = true
            } else if !pasteboardHasFileURLs {
                isExternalFileDragActive = false
            }
        }

        return isExternalFileDragActive
    }
}

// MARK: - Screen-Fit Scale Guard

public enum ScreenFitScaleCalculator {
    /// Clamps user scale (`0.8...1.4`) so the expanded island panel never overflows narrow or low-height displays.
    public static func clampedScale(
        requestedScale: Double,
        canvasSize: CGSize,
        screenVisibleSize: CGSize,
        margin: CGFloat = 24
    ) -> CGFloat {
        let base = CGFloat(max(0.8, min(1.4, requestedScale)))
        guard screenVisibleSize.width > margin * 2,
              screenVisibleSize.height > margin * 2,
              canvasSize.width > 0,
              canvasSize.height > 0
        else { return base }
        let maxW = (screenVisibleSize.width - margin * 2) / canvasSize.width
        let maxH = (screenVisibleSize.height - margin * 2) / canvasSize.height
        let fit = min(maxW, maxH)
        return max(0.65, min(base, fit))
    }
}
