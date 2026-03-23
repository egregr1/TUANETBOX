import XCTest
@testable import VLESSApp

final class ProfileStoreServiceTests: XCTestCase {
    func testPersistedStateRoundTripsWithNewFields() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let stateURL = directory.appendingPathComponent("profiles-state.json")
        let store = ProfileStoreService(stateURL: stateURL)

        let profileID = UUID()
        let state = PersistedAppState(
            profiles: [
                VLESSProfile(
                    id: profileID,
                    name: "Office",
                    rawURL: "vless://123e4567-e89b-12d3-a456-426614174000@example.com:443",
                    userID: "123e4567-e89b-12d3-a456-426614174000",
                    address: "example.com",
                    port: 443,
                    encryption: "none",
                    security: "tls",
                    transport: "tcp",
                    sni: nil,
                    flow: nil,
                    path: nil,
                    hostHeader: nil,
                    serviceName: nil,
                    allowInsecure: false,
                    alpn: [],
                    fingerprint: nil,
                    realityPublicKey: nil,
                    realityShortID: nil,
                    realitySpiderX: nil,
                    extraParameters: [:],
                    createdAt: Date(timeIntervalSince1970: 123)
                )
            ],
            lastUsedProfileID: profileID,
            selectedProfileID: profileID,
            proxyMode: .manual,
            launchAtLoginEnabled: true
        )

        try store.saveState(state)
        let loaded = try store.loadState()

        XCTAssertEqual(loaded.profiles.count, 1)
        XCTAssertEqual(loaded.lastUsedProfileID, profileID)
        XCTAssertEqual(loaded.selectedProfileID, profileID)
        XCTAssertEqual(loaded.proxyMode, .manual)
        XCTAssertTrue(loaded.launchAtLoginEnabled)
    }

    func testPersistedStateBackwardsCompatibilityDefaultsMissingFields() throws {
        let json = """
        {
          "lastUsedProfileID": null,
          "profiles": []
        }
        """.data(using: .utf8)!

        let decoder = JSONDecoder()
        let state = try decoder.decode(PersistedAppState.self, from: json)

        XCTAssertEqual(state.profiles, [])
        XCTAssertNil(state.selectedProfileID)
        XCTAssertEqual(state.proxyMode, .system)
        XCTAssertFalse(state.launchAtLoginEnabled)
    }
}
