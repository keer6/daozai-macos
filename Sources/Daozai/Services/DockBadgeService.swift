import Foundation
import AppKit
import ApplicationServices
import DaozaiCore

/// Reads unread badge labels from macOS Dock items using the public Accessibility API (`AXStatusLabel`).
/// Supports WeChat, QQ, WeCom, Feishu, DingTalk, Telegram, Discord, and Slack without touching chat contents.
@MainActor
public final class DockBadgeService {
    public private(set) var accessibilityTrusted: Bool = AXIsProcessTrusted()
    public var onBadgesChanged: (([MessengerUnreadBadge], [MessengerUnreadBadge]) -> Void)? // (current, newlyIncreased)

    private var timer: Timer?
    private var previousBadges: [MessengerKind: MessengerUnreadBadge] = [:]

    public init() {}

    public func checkAccessibilityStatus() -> Bool {
        let trusted = AXIsProcessTrusted()
        accessibilityTrusted = trusted
        return trusted
    }

    public func requestAccessibilityPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        accessibilityTrusted = AXIsProcessTrusted()
    }

    public func start() {
        guard timer == nil else { return }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 2.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.poll()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func activateMessenger(_ kind: MessengerKind) {
        let running = NSWorkspace.shared.runningApplications
        if let app = running.first(where: { app in
            guard let bid = app.bundleIdentifier else { return false }
            return kind.bundleIdentifiers.contains(bid)
        }) {
            app.activate(options: [.activateAllWindows])
            return
        }
        // Fallback: try launching by bundle ID
        for bid in kind.bundleIdentifiers {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }
    }

    private func poll() {
        let trusted = AXIsProcessTrusted()
        accessibilityTrusted = trusted
        guard trusted else {
            if !previousBadges.isEmpty {
                previousBadges = [:]
                onBadgesChanged?([], [])
            }
            return
        }

        let currentList = Self.readDockUnreadBadges()
        var currentMap: [MessengerKind: MessengerUnreadBadge] = [:]
        for badge in currentList {
            currentMap[badge.kind] = badge
        }

        var increased: [MessengerUnreadBadge] = []
        for (kind, badge) in currentMap {
            if let prev = previousBadges[kind] {
                if let newCount = badge.count, let oldCount = prev.count, newCount > oldCount {
                    increased.append(badge)
                } else if badge.label != prev.label && badge.count == nil {
                    increased.append(badge)
                }
            } else {
                increased.append(badge)
            }
        }

        if currentMap != previousBadges {
            previousBadges = currentMap
            onBadgesChanged?(currentList, increased)
        }
    }

    private static func readDockUnreadBadges() -> [MessengerUnreadBadge] {
        guard let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return []
        }

        let dockElement = AXUIElementCreateApplication(dockApp.processIdentifier)
        guard let topChildren = copyAXChildren(of: dockElement) else { return [] }

        var found: [MessengerKind: MessengerUnreadBadge] = [:]
        for child in topChildren {
            guard copyAXString(child, attr: kAXRoleAttribute) == kAXListRole as String,
                  let items = copyAXChildren(of: child)
            else { continue }

            for item in items {
                guard let statusLabel = copyAXString(item, attr: "AXStatusLabel"),
                      !statusLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else { continue }

                let title = copyAXString(item, attr: kAXTitleAttribute) ?? ""
                let urlStr = copyAXURLString(item)
                if let kind = MessengerKind.match(title: title, bundleURL: urlStr) {
                    found[kind] = MessengerUnreadBadge(kind: kind, label: statusLabel)
                }
            }
        }

        return MessengerKind.allCases.compactMap { found[$0] }
    }

    private static func copyAXChildren(of element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard err == .success, let array = value as? [AXUIElement] else { return nil }
        return array
    }

    private static func copyAXString(_ element: AXUIElement, attr: String) -> String? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attr as CFString, &value)
        guard err == .success else { return nil }
        if let str = value as? String { return str }
        if let num = value as? NSNumber { return num.stringValue }
        return nil
    }

    private static func copyAXURLString(_ element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, kAXURLAttribute as CFString, &value)
        guard err == .success else { return nil }
        if let url = value as? URL { return url.absoluteString }
        return value as? String
    }
}
