import Foundation

struct VLESSProfile: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var rawURL: String

    // Core VLESS fields
    var userID: String
    var address: String
    var port: Int

    // Transport/security fields
    var encryption: String
    var security: String
    var transport: String
    var sni: String?
    var flow: String?
    var path: String?
    var hostHeader: String?
    var serviceName: String?

    // Optional compatibility fields
    var allowInsecure: Bool
    var alpn: [String]
    var fingerprint: String?
    var realityPublicKey: String?
    var realityShortID: String?
    var realitySpiderX: String?

    // Parameters not used by this MVP generator.
    var extraParameters: [String: String]

    var createdAt: Date
}
