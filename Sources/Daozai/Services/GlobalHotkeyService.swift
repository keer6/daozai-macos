import Foundation
import Carbon
import DaozaiCore

/// Registers a customizable global macOS shortcut (`⌥Space`, `⌃Space`, or `⌘⇧D`) via Carbon
/// `RegisterEventHotKey` to toggle Daozai from any app without Accessibility permissions.
@MainActor
public final class GlobalHotkeyService {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?

    private static weak var activeInstance: GlobalHotkeyService?

    public init() {}

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
    }

    public func register(_ option: GlobalHotkeyOption, handler: @escaping () -> Void) {
        unregister()
        guard option != .disabled else { return }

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
            return
        }

        onTrigger = handler
        Self.activeInstance = self

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, _, _ in
            Task { @MainActor in
                GlobalHotkeyService.activeInstance?.onTrigger?()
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

        let hotKeyID = EventHotKeyID(signature: OSType(0x445A_4149), id: 1) // "DZAI"
        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    public func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        onTrigger = nil
    }
}
