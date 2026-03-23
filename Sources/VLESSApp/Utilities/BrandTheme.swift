import SwiftUI

enum BrandTheme {
    static let ink = Color.black
    static let inkSoft = Color(red: 0.08, green: 0.08, blue: 0.08)
    static let inkElevated = Color(red: 0.12, green: 0.12, blue: 0.12)
    static let orange = Color(red: 0.98, green: 0.50, blue: 0.16)
    static let orangeSoft = Color(red: 0.79, green: 0.39, blue: 0.11)
    static let ivory = Color.white
    static let sand = Color.white.opacity(0.68)
    static let success = Color(red: 0.57, green: 0.87, blue: 0.65)
    static let warning = orange
    static let danger = Color(red: 1.0, green: 0.42, blue: 0.35)
    static let card = Color.white.opacity(0.04)
    static let cardStrong = Color.white.opacity(0.07)
    static let stroke = Color.white.opacity(0.1)
    static let shadow = Color.black.opacity(0.35)
}
