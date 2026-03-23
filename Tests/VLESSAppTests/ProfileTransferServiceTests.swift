import XCTest
@testable import VLESSApp

final class ProfileTransferServiceTests: XCTestCase {
    func testBackupRoundTripPreservesProfiles() throws {
        let service = ProfileTransferService()
        let profile = VLESSProfile(
            id: UUID(),
            name: "Office",
            rawURL: "vless://123e4567-e89b-12d3-a456-426614174000@example.com:443#Office",
            userID: "123e4567-e89b-12d3-a456-426614174000",
            address: "example.com",
            port: 443,
            encryption: "none",
            security: "tls",
            transport: "ws",
            sni: "example.com",
            flow: nil,
            path: "/ws",
            hostHeader: "cdn.example.com",
            serviceName: nil,
            allowInsecure: false,
            alpn: [],
            fingerprint: nil,
            realityPublicKey: nil,
            realityShortID: nil,
            realitySpiderX: nil,
            extraParameters: [:],
            createdAt: Date(timeIntervalSince1970: 100)
        )

        let data = try service.backupData(for: [profile])
        let restored = try service.loadBackup(from: data)

        XCTAssertEqual(restored, [profile])
    }

    func testProfileLinksParsingHandlesMultipleLines() throws {
        let service = ProfileTransferService()
        let data = """
        vless://one

        vless://two
        """.data(using: .utf8)!

        let links = try service.loadProfileLinks(from: data)
        XCTAssertEqual(links, ["vless://one", "vless://two"])
    }
}
