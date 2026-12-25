import Foundation
import AppKit
import CoreGraphics
import DaozaiCore

/// Zero-permission window occlusion detector using `CGWindowListCopyWindowInfo`
/// and `WindowOcclusionMath` from `DaozaiCore`.
public enum WindowOcclusionService {
    public struct RunningAppCandidate: Identifiable, Equatable, Sendable {
        public var id: String { bundleID }
        public let bundleID: String
        public let name: String
        public let isBrowser: Bool

        public init(bundleID: String, name: String, isBrowser: Bool) {
            self.bundleID = bundleID
            self.name = name
            self.isBrowser = isBrowser
        }
    }

    /// Computes the collapsed island's global AppKit screen rectangle on `screen` for `.top`, `.left`, or `.right`.
    public static func collapsedIslandAppKitRect(
        on screen: NSScreen,
        dockEdge: IslandDockEdge,
        collapsedSize: CGSize,
        horizontalOffset: CGFloat = 0,
        edgeOffset: CGFloat = 0
    ) -> CGRect {
        let width = max(1, collapsedSize.width)
        let height = max(1, collapsedSize.height)
        switch dockEdge {
        case .top:
            let x = screen.frame.midX + horizontalOffset - width / 2.0
            let y = screen.frame.maxY - edgeOffset - height
            return CGRect(x: x, y: y, width: width, height: height)
        case .left:
            let x = screen.frame.minX + edgeOffset
            let centeredY = screen.visibleFrame.midY - height / 2.0
            let minY = screen.visibleFrame.minY
            let maxY = max(minY, screen.visibleFrame.maxY - height)
            let y = min(maxY, max(minY, centeredY))
            return CGRect(x: x, y: y, width: width, height: height)
        case .right:
            let x = screen.frame.maxX - edgeOffset - width
            let centeredY = screen.visibleFrame.midY - height / 2.0
            let minY = screen.visibleFrame.minY
            let maxY = max(minY, screen.visibleFrame.maxY - height)
            let y = min(maxY, max(minY, centeredY))
            return CGRect(x: x, y: y, width: width, height: height)
        }
    }

    /// Checks whether the frontmost matching application's visible layer-0 window overlaps the collapsed island rect.
    public static func isIslandOccluded(
        on screen: NSScreen,
        dockEdge: IslandDockEdge,
        collapsedSize: CGSize,
        horizontalOffset: CGFloat = 0,
        edgeOffset: CGFloat = 0,
        avoidBrowsers: Bool,
        customBundleIDs: [String]
    ) -> Bool {
        let islandRect = collapsedIslandAppKitRect(
            on: screen,
            dockEdge: dockEdge,
            collapsedSize: collapsedSize,
            horizontalOffset: horizontalOffset,
            edgeOffset: edgeOffset
        )
        return isIslandOccluded(
            on: screen,
            islandAppKitRect: islandRect,
            avoidBrowsers: avoidBrowsers,
            customBundleIDs: customBundleIDs
        )
    }

    /// Checks whether the frontmost matching application's visible layer-0 window overlaps `islandAppKitRect`.
    public static func isIslandOccluded(
        on screen: NSScreen,
        islandAppKitRect: CGRect,
        avoidBrowsers: Bool,
        customBundleIDs: [String]
    ) -> Bool {
        guard !islandAppKitRect.isNull, !islandAppKitRect.isEmpty else { return false }
        guard avoidBrowsers || !customBundleIDs.isEmpty else { return false }

        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            return false
        }
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let frontPID = frontApp.processIdentifier
        guard frontPID != selfPID else { return false }

        let primaryMaxY = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.maxY
            ?? NSScreen.main?.frame.maxY
            ?? screen.frame.maxY

        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let frontBundleID = frontApp.bundleIdentifier
        var candidateRects: [CGRect] = []

        for win in windows {
            guard let pid = win[kCGWindowOwnerPID as String] as? Int32, pid == frontPID else { continue }
            let layer = (win[kCGWindowLayer as String] as? Int) ?? 0
            let alpha = (win[kCGWindowAlpha as String] as? Double) ?? 1.0
            let isOnScreen = (win[kCGWindowIsOnscreen as String] as? Bool) ?? true

            guard WindowOcclusionMath.shouldConsiderWindow(
                ownerPID: pid,
                selfPID: selfPID,
                layer: layer,
                alpha: alpha,
                isOnScreen: isOnScreen,
                bundleID: frontBundleID,
                avoidBrowsers: avoidBrowsers,
                customBundleIDs: customBundleIDs
            ) else {
                continue
            }

            guard let boundsDict = win[kCGWindowBounds as String] as? NSDictionary,
                  let cgBounds = CGRect(dictionaryRepresentation: boundsDict),
                  cgBounds.width > 1, cgBounds.height > 1
            else {
                continue
            }

            let appKitRect = WindowOcclusionMath.quartzToAppKitRect(cgBounds, primaryScreenMaxY: primaryMaxY)
            // Only consider windows that intersect the target screen.
            if appKitRect.intersects(screen.frame) {
                candidateRects.append(appKitRect)
            }
        }

        return WindowOcclusionMath.isIslandOccluded(
            islandAppKitRect: islandAppKitRect,
            candidateWindowAppKitRects: candidateRects
        )
    }

    /// Lists regular GUI applications currently running for the avoidance settings picker.
    public static func runningCandidateApps() -> [RunningAppCandidate] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        var seen = Set<String>()
        var result: [RunningAppCandidate] = []

        for app in NSWorkspace.shared.runningApplications {
            guard app.processIdentifier != selfPID,
                  app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier,
                  !bundleID.isEmpty,
                  !WindowOcclusionMath.systemIgnoredBundleIDs.contains(bundleID),
                  seen.insert(bundleID.lowercased()).inserted
            else {
                continue
            }
            let name = app.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = (name?.isEmpty == false) ? name! : bundleID
            let isBrowser = WindowOcclusionMath.knownBrowserBundleIDs.contains(bundleID)
            result.append(RunningAppCandidate(bundleID: bundleID, name: displayName, isBrowser: isBrowser))
        }

        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
