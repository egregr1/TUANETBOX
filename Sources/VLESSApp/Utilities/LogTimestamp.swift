import Foundation

enum LogTimestamp {
    static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    static func line(_ message: String) -> String {
        "[\(formatter.string(from: Date()))] \(message)"
    }
}
