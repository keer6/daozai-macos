import Foundation
import IOKit.pwr_mgt

/// Native macOS Caffeinate / Keep-Awake service backed by IOKit `IOPMAssertionCreateWithName`.
/// Prevents idle display & system sleep while active and releases cleanly on toggle or app exit.
@MainActor
public final class KeepAwakeService {
    private var assertionID: IOPMAssertionID = 0
    public private(set) var isActive: Bool = false

    public init() {}

    deinit {
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
        }
    }

    @discardableResult
    public func setEnabled(_ enabled: Bool) -> Bool {
        if enabled == isActive { return isActive }
        if enabled {
            var newID: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Daozai Keep-Awake (Caffeinate)" as CFString,
                &newID
            )
            if result == kIOReturnSuccess {
                assertionID = newID
                isActive = true
            }
        } else {
            if assertionID != 0 {
                IOPMAssertionRelease(assertionID)
                assertionID = 0
            }
            isActive = false
        }
        return isActive
    }

    @discardableResult
    public func toggle() -> Bool {
        setEnabled(!isActive)
    }
}
