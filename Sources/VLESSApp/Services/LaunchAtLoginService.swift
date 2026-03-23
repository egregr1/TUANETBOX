import Foundation
import ServiceManagement

enum LaunchAtLoginError: LocalizedError {
    case unavailable
    case operationFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Launch at login is unavailable on this macOS version."
        case .operationFailed(let message):
            return "Failed to update launch at login: \(message)"
        }
    }
}

final class LaunchAtLoginService {
    func isEnabled() -> Bool {
        guard #available(macOS 13.0, *) else {
            return false
        }

        return SMAppService.mainApp.status == .enabled
    }

    func setEnabled(_ enabled: Bool) throws {
        guard #available(macOS 13.0, *) else {
            throw LaunchAtLoginError.unavailable
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            throw LaunchAtLoginError.operationFailed(error.localizedDescription)
        }
    }
}
