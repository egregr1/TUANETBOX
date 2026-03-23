import Foundation

enum ProxyMode: String, Codable, CaseIterable, Identifiable {
    case system
    case manual

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system:
            return "System"
        case .manual:
            return "Manual"
        }
    }

    var statusText: String {
        switch self {
        case .system:
            return "System proxy"
        case .manual:
            return "Manual"
        }
    }
}
