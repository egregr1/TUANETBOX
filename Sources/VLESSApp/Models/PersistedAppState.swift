import Foundation

struct PersistedAppState: Codable {
    var profiles: [VLESSProfile]
    var lastUsedProfileID: UUID?
    var proxyMode: ProxyMode
    var launchAtLoginEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case profiles
        case lastUsedProfileID
        case proxyMode
        case launchAtLoginEnabled
    }

    init(
        profiles: [VLESSProfile],
        lastUsedProfileID: UUID?,
        proxyMode: ProxyMode,
        launchAtLoginEnabled: Bool
    ) {
        self.profiles = profiles
        self.lastUsedProfileID = lastUsedProfileID
        self.proxyMode = proxyMode
        self.launchAtLoginEnabled = launchAtLoginEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        profiles = try container.decodeIfPresent([VLESSProfile].self, forKey: .profiles) ?? []
        lastUsedProfileID = try container.decodeIfPresent(UUID.self, forKey: .lastUsedProfileID)
        proxyMode = try container.decodeIfPresent(ProxyMode.self, forKey: .proxyMode) ?? .system
        launchAtLoginEnabled = try container.decodeIfPresent(Bool.self, forKey: .launchAtLoginEnabled) ?? false
    }

    static let empty = PersistedAppState(
        profiles: [],
        lastUsedProfileID: nil,
        proxyMode: .system,
        launchAtLoginEnabled: false
    )
}
