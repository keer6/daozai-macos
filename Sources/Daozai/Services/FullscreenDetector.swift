import Foundation
import AppKit
import CoreGraphics

/// Zero-permission detector for fullscreen apps, videos, presentations, and games
/// occupying the screen where Daozai is currently docked.
public enum FullscreenDetector {
    /// Returns true if the frontmost application owns a normal-layer window covering >= 96%
    /// of the given screen's full frame (excluding Finder desktop windows and Daozai itself).
    public static func isFullscreenActive(on screen: NSScreen) -> Bool {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { return false }

        let frontBundle = frontApp.bundleIdentifier ?? ""
        if frontBundle == "com.apple.finder" || frontBundle == "com.apple.dock" {
            return false
        }

        // Convert AppKit bottom-left screen rect into CoreGraphics global top-left coordinates.
        let primaryMaxY = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.maxY
            ?? NSScreen.main?.frame.maxY
            ?? screen.frame.maxY

        let screenCG = CGRect(
            x: screen.frame.minX,
            y: primaryMaxY - screen.frame.maxY,
            width: screen.frame.width,
            height: screen.frame.height
        )
        let screenArea = screenCG.width * screenCG.height
        guard screenArea > 0 else { return false }

        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let frontPID = frontApp.processIdentifier
        for win in windows {
            guard let pid = win[kCGWindowOwnerPID as String] as? Int32, pid == frontPID else { continue }
            let layer = (win[kCGWindowLayer as String] as? Int) ?? 0
            // Normal app windows (0) or fullscreen game/video overlays (up to status bar)
            guard layer == 0 || layer == 24 || layer == 25 else { continue }
            guard let boundsDict = win[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict)
            else { continue }

            let intersection = bounds.intersection(screenCG)
            guard !intersection.isNull else { continue }
            let coverageW = intersection.width / screenCG.width
            let coverageH = intersection.height / screenCG.height
            // True fullscreen covers full width and reaches >= 96% height (including over/under notch)
            if coverageW >= 0.98 && coverageH >= 0.95 {
                return true
            }
        }
        return false
    }
}
