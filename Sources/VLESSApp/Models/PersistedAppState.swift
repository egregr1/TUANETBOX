import Foundation

struct PersistedAppState: Codable {
    var profiles: [VLESSProfile]
    var lastUsedProfileID: UUID?
    var selectedProfileID: UUID?
    var proxyMode: ProxyMode
    var launchAtLoginEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case profiles
        case lastUsedProfileID
        case selectedProfileID
        case proxyMode
        case launchAtLoginEnabled
    }

    init(
        profiles: [VLESSProfile],
        lastUsedProfileID: UUID?,
        selectedProfileID: UUID?,
        proxyMode: ProxyMode,
        launchAtLoginEnabled: Bool
    ) {
        self.profiles = profiles
        self.lastUsedProfileID = lastUsedProfileID
        self.selectedProfileID = selectedProfileID
        self.proxyMode = proxyMode
        self.launchAtLoginEnabled = launchAtLoginEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        profiles = try container.decodeIfPresent([VLESSProfile].self, forKey: .profiles) ?? []
        lastUsedProfileID = try container.decodeIfPresent(UUID.self, forKey: .lastUsedProfileID)
        selectedProfileID = try container.decodeIfPresent(UUID.self, forKey: .selectedProfileID)
        proxyMode = try container.decodeIfPresent(ProxyMode.self, forKey: .proxyMode) ?? .system
        launchAtLoginEnabled = try container.decodeIfPresent(Bool.self, forKey: .launchAtLoginEnabled) ?? false
    }

    static let empty = PersistedAppState(
        profiles: [],
        lastUsedProfileID: nil,
        selectedProfileID: nil,
        proxyMode: .system,
        launchAtLoginEnabled: false
    )
}
