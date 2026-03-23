import Foundation

enum ProxyMode: String, Codable, CaseIterable, Identifiable {
    case system
    case manual

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system:
            return "Системный"
        case .manual:
            return "Ручной"
        }
    }

    var statusText: String {
        switch self {
        case .system:
            return "Системный прокси"
        case .manual:
            return "Ручной"
        }
    }
}
