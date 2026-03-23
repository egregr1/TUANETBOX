import Foundation

struct XrayBinaryStatus: Equatable {
    enum State: Equatable {
        case available
        case missing
        case invalid(String)
    }

    var state: State
    var executablePath: String?
    var versionLine: String?

    static let unavailable = XrayBinaryStatus(state: .missing, executablePath: nil, versionLine: nil)

    var isAvailable: Bool {
        if case .available = state {
            return true
        }
        return false
    }

    var displayVersion: String {
        versionLine ?? "Недоступно"
    }

    var displayPath: String {
        executablePath ?? "Не найден"
    }

    var userMessage: String? {
        switch state {
        case .available:
            return nil
        case .missing:
            return "Бинарник Xray не найден. Установите или вложите `xray` перед подключением."
        case .invalid(let message):
            return message
        }
    }
}
