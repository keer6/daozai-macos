import Foundation
import ServiceManagement

/// Manages native macOS Login Item registration via `SMAppService.mainApp`.
public enum LoginItemService {
    public static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    public static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled: return "已开启开机自启"
        case .requiresApproval: return "需在「系统设置 → 登录项」中允许"
        case .notRegistered: return "未开启"
        case .notFound: return "需先放入应用程序目录"
        @unknown default: return "未知状态"
        }
    }

    @discardableResult
    public static func setEnabled(_ enable: Bool) -> Bool {
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}
