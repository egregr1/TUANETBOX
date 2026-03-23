import Foundation

struct ConnectionDiagnostics: Equatable {
    var serverAddress: String?
    var serverResolvedIP: String?
    var pingMilliseconds: Double?
    var localIPAddress: String?
    var publicIPAddress: String?
    var proxiedPublicIPAddress: String?
    var updatedAt: Date?
    var errorMessage: String?

    static let empty = ConnectionDiagnostics(
        serverAddress: nil,
        serverResolvedIP: nil,
        pingMilliseconds: nil,
        localIPAddress: nil,
        publicIPAddress: nil,
        proxiedPublicIPAddress: nil,
        updatedAt: nil,
        errorMessage: nil
    )
}
