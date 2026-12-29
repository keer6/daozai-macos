import Foundation
import Carbon
import DaozaiCore

public enum SecondaryHotkeyAction: UInt32, CaseIterable, Sendable {
    case toggleMinimal = 2
    case toggleClickThrough = 3
    case pickColor = 4
    case openWorkbench = 5
}

/// Registers customizable global macOS shortcuts via Carbon `RegisterEventHotKey`
/// without requiring Accessibility permissions:
/// - Main toggle (`⌥Space`, `⌃Space`, or `⌘⇧D`)
/// - Optional secondary action hotkeys (`⌃⌥M` minimal strip, `⌃⌥P` pass-through, `⌃⌥C` color picker, `⌃⌥W` workbench).
@MainActor
public final class GlobalHotkeyService {
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private var handlers: [UInt32: () -> Void] = [:]

    private static weak var activeInstance: GlobalHotkeyService?
    private static let signature: OSType = 0x445A_4149 // "DZAI"

    public init() {}

    deinit {
        for ref in hotKeyRefs { UnregisterEventHotKey(ref) }
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
    }

    public func register(
        _ option: GlobalHotkeyOption,
        enableSecondary: Bool = false,
        handler: @escaping () -> Void,
        secondaryHandler: ((SecondaryHotkeyAction) -> Void)? = nil
    ) {
        unregister()

        let hasMain = option != .disabled
        guard hasMain || enableSecondary else { return }

        Self.activeInstance = self

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, event, _ in
            var hkID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hkID
            )
            let id = (status == noErr) ? hkID.id : 1
            Task { @MainActor in
                GlobalHotkeyService.activeInstance?.handlers[id]?()
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            nil,
            &eventHandlerRef
        )

        if hasMain {
            let keyCode: UInt32
            let modifiers: UInt32
            switch option {
            case .optionSpace:
                keyCode = UInt32(kVK_Space)
                modifiers = UInt32(optionKey)
            case .controlSpace:
                keyCode = UInt32(kVK_Space)
                modifiers = UInt32(controlKey)
            case .commandShiftD:
                keyCode = UInt32(kVK_ANSI_D)
                modifiers = UInt32(cmdKey | shiftKey)
            case .disabled:
                keyCode = 0
                modifiers = 0
            }
            registerKey(id: 1, keyCode: keyCode, modifiers: modifiers, action: handler)
        }

        if enableSecondary, let secondaryHandler {
            let ctrlOpt = UInt32(controlKey | optionKey)
            registerKey(id: SecondaryHotkeyAction.toggleMinimal.rawValue, keyCode: UInt32(kVK_ANSI_M), modifiers: ctrlOpt) {
                secondaryHandler(.toggleMinimal)
            }
            registerKey(id: SecondaryHotkeyAction.toggleClickThrough.rawValue, keyCode: UInt32(kVK_ANSI_P), modifiers: ctrlOpt) {
                secondaryHandler(.toggleClickThrough)
            }
            registerKey(id: SecondaryHotkeyAction.pickColor.rawValue, keyCode: UInt32(kVK_ANSI_C), modifiers: ctrlOpt) {
                secondaryHandler(.pickColor)
            }
            registerKey(id: SecondaryHotkeyAction.openWorkbench.rawValue, keyCode: UInt32(kVK_ANSI_W), modifiers: ctrlOpt) {
                secondaryHandler(.openWorkbench)
            }
        }
    }

    private func registerKey(id: UInt32, keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        handlers[id] = action
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        if RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref) == noErr,
           let ref {
            hotKeyRefs.append(ref)
        }
    }

    public func unregister() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        handlers.removeAll()
    }
}
