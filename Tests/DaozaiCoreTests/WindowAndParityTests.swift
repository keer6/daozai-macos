import Foundation
import CoreGraphics
import Testing
@testable import DaozaiCore

@Suite("Window Interaction & Parity Tests")
struct WindowAndParityTests {

    @Test("IslandHitGeometry multi-edge rects maintain zero non-drag overhang and 44pt file-drag band")
    func multiEdgeHitGeometry() {
        let sideCanvas = CGSize(width: 520, height: 420)
        let pill = CGSize(width: 36, height: 140)

        // Non-drag collapsed .left: strictly anchored at x=0 with zero overhang
        let leftNoDrag = IslandHitGeometry.interactiveRect(
            canvasSize: sideCanvas,
            activeSize: pill,
            edgeOffset: 0,
            dockEdge: .left,
            isExpanded: false,
            isFileDrag: false
        )
        #expect(leftNoDrag == CGRect(x: 0, y: 140, width: 36, height: 140))
        #expect(!leftNoDrag.contains(CGPoint(x: 40, y: 210)))

        // File-drag collapsed .left expands to 44pt band
        let leftDrag = IslandHitGeometry.interactiveRect(
            canvasSize: sideCanvas,
            activeSize: pill,
            edgeOffset: 0,
            dockEdge: .left,
            isExpanded: false,
            isFileDrag: true
        )
        #expect(leftDrag.width == 44)
        #expect(leftDrag.contains(CGPoint(x: 42, y: 210)))

        // Non-drag collapsed .right flush to right edge
        let rightNoDrag = IslandHitGeometry.interactiveRect(
            canvasSize: sideCanvas,
            activeSize: pill,
            edgeOffset: 0,
            dockEdge: .right,
            isExpanded: false,
            isFileDrag: false
        )
        #expect(rightNoDrag == CGRect(x: 484, y: 140, width: 36, height: 140))

        // Top file-drag 44pt band vs non-drag zero overhang
        let topCanvas = CGSize(width: 620, height: 340)
        let topPill = CGSize(width: 300, height: 32)
        let topNoDrag = IslandHitGeometry.interactiveRect(
            canvasSize: topCanvas,
            activeSize: topPill,
            edgeOffset: 0,
            dockEdge: .top,
            isExpanded: false,
            isFileDrag: false
        )
        #expect(topNoDrag.height == 32)
        #expect(!topNoDrag.contains(CGPoint(x: 310, y: 38)))

        let topDrag = IslandHitGeometry.interactiveRect(
            canvasSize: topCanvas,
            activeSize: topPill,
            edgeOffset: 0,
            dockEdge: .top,
            isExpanded: false,
            isFileDrag: true
        )
        #expect(topDrag.height == 44)
        #expect(topDrag.contains(CGPoint(x: 310, y: 40)))

        // Fullscreen edge-peek zones
        #expect(IslandHitGeometry.isInFullscreenEdgePeek(localPoint: CGPoint(x: 310, y: 2), canvasSize: topCanvas, dockEdge: .top))
        #expect(!IslandHitGeometry.isInFullscreenEdgePeek(localPoint: CGPoint(x: 310, y: 10), canvasSize: topCanvas, dockEdge: .top))
        #expect(IslandHitGeometry.isInFullscreenEdgePeek(localPoint: CGPoint(x: 2, y: 210), canvasSize: sideCanvas, dockEdge: .left))
        #expect(IslandHitGeometry.isInFullscreenEdgePeek(localPoint: CGPoint(x: 518, y: 210), canvasSize: sideCanvas, dockEdge: .right))
    }

    @Test("OLEDPixelShiftCalculator walks symmetrically on non-docked axis and converges 1pt per frame")
    func oledPixelShiftCalculator() {
        var prev = OLEDPixelShiftCalculator.offset(elapsed: 0)
        #expect(prev == 0)
        var minVal = prev
        var maxVal = prev
        for step in 1...(OLEDPixelShiftCalculator.cycleSteps * 2) {
            let cur = OLEDPixelShiftCalculator.offset(elapsed: Double(step) * OLEDPixelShiftCalculator.stepSeconds)
            #expect(abs(cur - prev) == 1)
            minVal = min(minVal, cur)
            maxVal = max(maxVal, cur)
            prev = cur
        }
        #expect(minVal == -3)
        #expect(maxVal == 3)
        #expect(OLEDPixelShiftCalculator.offset(elapsed: Double(OLEDPixelShiftCalculator.cycleSteps) * OLEDPixelShiftCalculator.stepSeconds) == 0)

        let maxElapsed = 3.0 * OLEDPixelShiftCalculator.stepSeconds
        #expect(OLEDPixelShiftCalculator.shift(enabled: true, dockEdge: .top, elapsed: maxElapsed) == CGPoint(x: 3, y: 0))
        #expect(OLEDPixelShiftCalculator.shift(enabled: true, dockEdge: .left, elapsed: maxElapsed) == CGPoint(x: 0, y: 3))
        #expect(OLEDPixelShiftCalculator.shift(enabled: false, dockEdge: .right, elapsed: maxElapsed) == .zero)

        var pos = CGPoint(x: 3, y: 0)
        for _ in 0..<3 {
            pos = OLEDPixelShiftCalculator.toward(current: pos, target: .zero)
        }
        #expect(pos == .zero)
        #expect(OLEDPixelShiftCalculator.shouldMove(isExpanded: false, isDragging: false, isEditing: false))
        #expect(!OLEDPixelShiftCalculator.shouldMove(isExpanded: true, isDragging: false, isEditing: false))
        #expect(OLEDPixelShiftCalculator.untilNextStep(elapsed: 0) == 45)
    }

    @Test("TrackpadSwipeStateMachine handles inertia decay, inner scroll bypass, and header-gated collapse")
    func trackpadSwipeStateMachine() {
        var sm = TrackpadSwipeStateMachine()

        // Horizontal swipe triggers page flip once, ignores inertia tail
        #expect(sm.handleScroll(deltaX: -45, deltaY: 5, phase: .began, isMomentum: false, timestamp: 1.0, isExpanded: true) == .none)
        #expect(sm.handleScroll(deltaX: -45, deltaY: 5, phase: .changed, isMomentum: false, timestamp: 1.05, isExpanded: true) == .flipPage(delta: 1))
        // Inertia coasting must not double-flip
        #expect(sm.handleScroll(deltaX: -90, deltaY: 0, phase: .changed, isMomentum: true, timestamp: 1.10, isExpanded: true) == .none)

        // Bypassed when pointer is inside inner horizontal scroller
        sm.reset()
        #expect(sm.handleScroll(deltaX: -100, deltaY: 0, phase: .changed, isMomentum: false, timestamp: 2.0, isExpanded: true, inHorizontalScrollRegion: true) == .none)

        // Vertical expand on collapsed island
        sm.reset()
        #expect(sm.handleScroll(deltaX: 0, deltaY: 65, phase: .changed, isMomentum: false, timestamp: 3.0, isExpanded: false) == .expand)

        // Vertical collapse MUST NOT trigger in main ScrollView body, only in top header bar
        sm.reset()
        #expect(sm.handleScroll(deltaX: 0, deltaY: -80, phase: .changed, isMomentum: false, timestamp: 4.0, isExpanded: true, inTopHeaderBar: false) == .none)
        #expect(sm.handleScroll(deltaX: 0, deltaY: -80, phase: .changed, isMomentum: false, timestamp: 4.05, isExpanded: true, inTopHeaderBar: true) == .collapse)
    }

    @Test("CollapsedWingOverflowLayout drops lowest priority items and emits +N badge")
    func collapsedWingOverflowLayout() {
        let items = [
            CollapsedWingItem(id: "clock", length: 44, priority: 100),
            CollapsedWingItem(id: "weather", length: 46, priority: 80),
            CollapsedWingItem(id: "quota", length: 40, priority: 40),
            CollapsedWingItem(id: "mail", length: 28, priority: 60),
            CollapsedWingItem(id: "perf", length: 64, priority: 20)
        ]

        // Fits all
        let full = CollapsedWingOverflowLayout.layout(items: items, maxAvailableLength: 300)
        #expect(full.overflowCount == 0)
        #expect(full.visibleIDs == ["clock", "weather", "quota", "mail", "perf"])

        // Tight wing drops lowest priority (`perf`, then `quota`) and reserves space for +N badge
        let tight = CollapsedWingOverflowLayout.layout(items: items, maxAvailableLength: 170)
        #expect(tight.overflowCount == 2)
        #expect(tight.visibleIDs == ["clock", "weather", "mail"])
        #expect(tight.usedLength <= 170)
    }

    @Test("WindowOcclusionMath converts Quartz to AppKit coordinates and filters candidate windows")
    func windowOcclusionMath() {
        // Primary screen 1440x900; Quartz top-left window (x:400, y:0, w:600, h:400) -> AppKit y = 900 - 400 = 500
        let cgRect = CGRect(x: 400, y: 0, width: 600, height: 400)
        let appKitRect = WindowOcclusionMath.quartzToAppKitRect(cgRect, primaryScreenMaxY: 900)
        #expect(appKitRect == CGRect(x: 400, y: 500, width: 600, height: 400))

        let islandAppKit = CGRect(x: 560, y: 862, width: 320, height: 38)
        #expect(WindowOcclusionMath.isIslandOccluded(islandAppKitRect: islandAppKit, candidateWindowAppKitRects: [appKitRect]))

        let nonOverlapping = WindowOcclusionMath.quartzToAppKitRect(CGRect(x: 0, y: 100, width: 300, height: 400), primaryScreenMaxY: 900)
        #expect(!WindowOcclusionMath.isIslandOccluded(islandAppKitRect: islandAppKit, candidateWindowAppKitRects: [nonOverlapping]))

        // Filtering checks
        #expect(WindowOcclusionMath.shouldConsiderWindow(
            ownerPID: 200, selfPID: 100, layer: 0, alpha: 1.0, isOnScreen: true,
            bundleID: "com.google.Chrome", avoidBrowsers: true, customBundleIDs: []
        ))
        #expect(!WindowOcclusionMath.shouldConsiderWindow(
            ownerPID: 100, selfPID: 100, layer: 0, alpha: 1.0, isOnScreen: true,
            bundleID: "com.google.Chrome", avoidBrowsers: true, customBundleIDs: []
        ))
        #expect(!WindowOcclusionMath.shouldConsiderWindow(
            ownerPID: 200, selfPID: 100, layer: 25, alpha: 1.0, isOnScreen: true,
            bundleID: "com.google.Chrome", avoidBrowsers: true, customBundleIDs: []
        ))
        #expect(WindowOcclusionMath.shouldConsiderWindow(
            ownerPID: 300, selfPID: 100, layer: 0, alpha: 1.0, isOnScreen: true,
            bundleID: "com.figma.Desktop", avoidBrowsers: false, customBundleIDs: ["com.figma.Desktop"]
        ))
    }

    @Test("ShelfBatchMath deduplicates staged filenames and validates image bounds/stitch layout")
    func shelfBatchMath() {
        var used = Set<String>()
        #expect(ShelfBatchMath.deduplicatedFilename("/tmp/a/Photo.PNG", usedLowercasedNames: &used) == "Photo.PNG")
        #expect(ShelfBatchMath.deduplicatedFilename("/tmp/b/photo.png", usedLowercasedNames: &used) == "photo (2).png")
        #expect(ShelfBatchMath.deduplicatedFilename("/tmp/c/photo.png", usedLowercasedNames: &used) == "photo (3).png")
        #expect(ShelfBatchMath.deduplicatedFilename("/tmp/README", usedLowercasedNames: &used) == "README")
        #expect(ShelfBatchMath.deduplicatedFilename("/tmp/README", usedLowercasedNames: &used) == "README (2)")

        #expect(ShelfBatchMath.validateImageBounds(fileBytes: 1024, width: 1920, height: 1080))
        #expect(!ShelfBatchMath.validateImageBounds(fileBytes: 65 * 1024 * 1024, width: 1920, height: 1080))
        #expect(!ShelfBatchMath.validateImageBounds(fileBytes: 1024, width: 6000, height: 5000)) // 30M > 24M

        let stitch = ShelfBatchMath.computeVerticalStitchLayout(imageSizes: [(2880, 1440), (720, 720)])
        #expect(stitch?.targetWidth == 1440)
        #expect(stitch?.scaledHeights == [720, 1440])
        #expect(stitch?.totalHeight == 2160)
    }

    @Test("QWeather models enforce host, monthly 5000 budget, rollover, and unit mapping")
    func qweatherModelsAndBudget() throws {
        #expect((try? QWeatherHostValidator.normalizeHost(" HTTPS://EXAMPLE.re.qweatherapi.com ").get()) == "example.re.qweatherapi.com")
        for bad in ["", "qweatherapi.com", "evilqweatherapi.com", "http://x.qweatherapi.com", "https://x.qweatherapi.com/", "x.qweatherapi.com:443", "user@x.qweatherapi.com", "x.qweatherapi.com?key=1"] {
            if case .success = QWeatherHostValidator.normalizeHost(bad) {
                Issue.record("Expected failure for host: \(bad)")
            }
        }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("daozai-qw-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let usageURL = tempDir.appendingPathComponent("qweather-usage.json")
        let initial = QWeatherUsageRecord(month: "2026-11", attempts: 4998)
        try JSONEncoder().encode(initial).write(to: usageURL)

        let tracker = QWeatherBudgetTracker(fileURL: usageURL)
        #expect(try tracker.reserveAttempt(month: "2026-11") == 4999)
        #expect(try tracker.reserveAttempt(month: "2026-11") == 5000)
        #expect(throws: QWeatherError.monthlyLimitReached) {
            try tracker.reserveAttempt(month: "2026-11")
        }
        // Month rollover resets counter
        #expect(try tracker.reserveAttempt(month: "2026-12") == 1)
        #expect(tracker.currentUsage(month: "2026-12") == 1)

        // Parsing & unit mapping
        let loc = QWeatherLocation(name: "杭州", region: "浙江省 · 杭州市", latitude: 30.27, longitude: 120.15, timezoneID: "Asia/Shanghai")
        let currentJSON = """
        {
          "validTime": "2026-11-14T18:00+08:00",
          "temperature": {"value": 21.5, "unit": "°C"},
          "feelsLike": {"value": 293.15, "unit": "K"},
          "condition": {"code": "305", "text": "小雨"},
          "humidity": 0.68,
          "wind": {"speed": {"value": 4.5, "unit": "m/s"}}
        }
        """
        let cur = try QWeatherParser.parseCurrentWeather(data: Data(currentJSON.utf8), location: loc)
        #expect(cur.temperature == 21.5)
        #expect(abs(cur.apparentTemperature - 20.0) < 0.01)
        #expect(cur.humidity == 68)
        #expect(abs(cur.windSpeedKmh - 16.2) < 0.01)
        #expect(cur.wmoCode == 61)
    }

    @Test("AppSettings migrates v0.6 pages independently from Time Island migration")
    func appSettingsIndependentMigrations() throws {
        // Legacy config missing both flags gets .timeIsland, .aiQuota, and .mail
        let legacyJSON = #"{"enabledPages":["music","weather"],"dockEdge":"left","aiQuotaRefreshMinutes":999,"mailPollSeconds":42}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        #expect(decoded.enabledPages.contains(.timeIsland))
        #expect(decoded.enabledPages.contains(.aiQuota))
        #expect(decoded.enabledPages.contains(.mail))
        #expect(decoded.dockEdge == .left)
        #expect(decoded.aiQuotaRefreshMinutes == 60) // clamped 1...60
        #expect(decoded.mailPollSeconds == 120)      // invalid -> fallback 120

        // Already-migrated config where user disabled .aiQuota must NOT re-enable .aiQuota
        let optedOutJSON = #"{"hasMigratedTimeIsland":true,"hasMigratedV06Pages":true,"enabledPages":["music","mail"]}"#
        let optedOut = try JSONDecoder().decode(AppSettings.self, from: Data(optedOutJSON.utf8))
        #expect(!optedOut.enabledPages.contains(.aiQuota))
        #expect(optedOut.enabledPages.contains(.mail))
    }

    @Test("FileDragSessionTracker ignores stale drag pasteboard on clicks and internal drag-outs, detects genuine external file drags")
    func fileDragSessionTracker() {
        var tracker = FileDragSessionTracker(initialChangeCount: 42)
        func eval(_ isMouseDown: Bool, _ changeCount: Int, _ hasFiles: Bool) -> Bool {
            tracker.evaluate(isMouseDown: isMouseDown, dragChangeCount: changeCount, pasteboardHasFileURLs: hasFiles)
        }

        // 1. Stale `.drag` pasteboard still holds old file URLs (changeCount unchanged at 42).
        // Clicking page-switch arrows/dots inside Daozai must NEVER activate external file drag.
        tracker.markLocalMouseDown(dragChangeCount: 42)
        #expect(!eval(true, 42, true))
        tracker.markMouseUp(dragChangeCount: 42)
        #expect(!eval(false, 42, true))

        // Even without markLocalMouseDown (e.g. clicking another app or non-activating panel), unchanged changeCount stays false.
        #expect(!eval(true, 42, true))
        #expect(!eval(false, 42, true))

        // 2. Genuine external Finder file drag: changeCount bumps 42 -> 43 while mouse is held outside Daozai.
        #expect(eval(true, 43, true))
        // Stays active across subsequent frames while mouse remains held down.
        #expect(eval(true, 43, true))
        // Resets immediately on mouse up, and subsequent clicks with stale changeCount 43 stay false.
        #expect(!eval(false, 43, true))
        #expect(!eval(true, 43, true))

        // 3. External non-file drag (e.g. selecting/dragging text in browser): changeCount bumps 43 -> 44 without file URLs.
        #expect(!eval(false, 43, false))
        #expect(!eval(true, 44, false))
        #expect(!eval(false, 44, false))

        // 4. Dragging a file OUT of Daozai's own Shelf bumps changeCount 44 -> 45, but startedInsideApp blocks incoming Shelf trigger.
        tracker.markLocalMouseDown(dragChangeCount: 44)
        #expect(!eval(true, 45, true))
        tracker.markMouseUp(dragChangeCount: 45)
        #expect(!eval(false, 45, true))

        // 5. Fast Finder drag that enters NSDraggingDestination directly sets active external drag cleanly.
        tracker.markExternalDragEntered(dragChangeCount: 46)
        #expect(eval(true, 46, true))
        tracker.markMouseUp(dragChangeCount: 46)
        #expect(!tracker.isExternalFileDragActive)
    }
}
