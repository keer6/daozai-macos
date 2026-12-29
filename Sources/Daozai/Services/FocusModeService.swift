import Foundation
import DaozaiCore

/// Lightweight zero-permission reader for macOS system Focus / Do Not Disturb active state.
/// Gracefully returns `.inactive` whenever macOS privacy boundaries prevent reading `Assertions.json`.
public enum FocusModeService {
    public static func currentState() -> SystemFocusState {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let assertionsURL = home.appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
        if let data = try? Data(contentsOf: assertionsURL) {
            return FocusModeAssertionParser.parseAssertionsJSON(data)
        }
        return .inactive
    }
}
