import Foundation
import CoreGraphics

enum AppConstants {
    static let productName = "TUANETBOX"
    static let appSupportDirectoryName = "TUANETBOX"
    static let persistedStateFileName = "profiles-state.json"
    static let maxLogLines = 500

    enum Ports {
        static let socks = 10808
        static let http = 10809
    }

    enum Window {
        static let defaultWidth: CGFloat = 430
        static let defaultHeight: CGFloat = 736
        static let minWidth: CGFloat = 430
        static let minHeight: CGFloat = 736
        static let maxWidth: CGFloat = 430
        static let maxHeight: CGFloat = 736
    }
}
