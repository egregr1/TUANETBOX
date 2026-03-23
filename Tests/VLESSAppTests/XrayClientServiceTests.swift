import XCTest
@testable import VLESSApp

final class XrayClientServiceTests: XCTestCase {
    func testParseVLESSURLParsesCommonTLSWSFields() throws {
        let service = XrayClientService()

        let result = try service.parseVLESSURL(
            "vless://123e4567-e89b-12d3-a456-426614174000@example.com:443?encryption=none&security=tls&type=ws&host=cdn.example.com&path=%2Fws&sni=example.com#MyProfile"
        )

        XCTAssertEqual(result.profile.name, "MyProfile")
        XCTAssertEqual(result.profile.userID, "123e4567-e89b-12d3-a456-426614174000")
        XCTAssertEqual(result.profile.address, "example.com")
        XCTAssertEqual(result.profile.port, 443)
        XCTAssertEqual(result.profile.security, "tls")
        XCTAssertEqual(result.profile.transport, "ws")
        XCTAssertEqual(result.profile.hostHeader, "cdn.example.com")
        XCTAssertEqual(result.profile.path, "/ws")
        XCTAssertEqual(result.profile.sni, "example.com")
    }

    func testParseVLESSURLAllowsOverriddenProfileName() throws {
        let service = XrayClientService()

        let result = try service.parseVLESSURL(
            "vless://123e4567-e89b-12d3-a456-426614174000@example.com:8443?security=none&type=tcp#OldName",
            overrideName: "Office"
        )

        XCTAssertEqual(result.profile.name, "Office")
    }

    func testGenerateXrayConfigProducesStableOutboundStructure() throws {
        let service = XrayClientService()
        let profile = VLESSProfile(
            id: UUID(),
            name: "Test",
            rawURL: "vless://123e4567-e89b-12d3-a456-426614174000@example.com:443?security=tls&type=ws&host=cdn.example.com&path=%2Fws&sni=example.com#Test",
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
            alpn: ["h2", "http/1.1"],
            fingerprint: nil,
            realityPublicKey: nil,
            realityShortID: nil,
            realitySpiderX: nil,
            extraParameters: [:],
            createdAt: Date(timeIntervalSince1970: 0)
        )

        let config = try service.generateXrayConfig(for: profile)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: config.data) as? [String: Any])
        let outbounds = try XCTUnwrap(object["outbounds"] as? [[String: Any]])
        let proxyOutbound = try XCTUnwrap(outbounds.first)
        let streamSettings = try XCTUnwrap(proxyOutbound["streamSettings"] as? [String: Any])
        let wsSettings = try XCTUnwrap(streamSettings["wsSettings"] as? [String: Any])

        XCTAssertEqual(proxyOutbound["protocol"] as? String, "vless")
        XCTAssertEqual(streamSettings["security"] as? String, "tls")
        XCTAssertEqual(streamSettings["network"] as? String, "ws")
        XCTAssertEqual(wsSettings["path"] as? String, "/ws")
    }
}
