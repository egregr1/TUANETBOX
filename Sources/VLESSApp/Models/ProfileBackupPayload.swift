import Foundation

struct ProfileBackupPayload: Codable {
    let formatVersion: Int
    let exportedAt: Date
    let productName: String
    let profiles: [VLESSProfile]

    static func make(profiles: [VLESSProfile]) -> ProfileBackupPayload {
        ProfileBackupPayload(
            formatVersion: 1,
            exportedAt: Date(),
            productName: AppConstants.productName,
            profiles: profiles
        )
    }
}
