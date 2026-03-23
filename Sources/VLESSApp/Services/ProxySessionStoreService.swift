import Foundation

final class ProxySessionStoreService {
    private let stateURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(appSupportDirectoryName: String = AppConstants.appSupportDirectoryName) {
        let baseDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let appSupportDirectory = baseDirectory.appendingPathComponent(appSupportDirectoryName, isDirectory: true)
        stateURL = appSupportDirectory.appendingPathComponent("proxy-session.json")
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func save(snapshot: ProxySnapshot) throws {
        try FileManager.default.createDirectory(
            at: stateURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try encoder.encode(snapshot)
        try data.write(to: stateURL, options: .atomic)
    }

    func load() throws -> ProxySnapshot? {
        guard FileManager.default.fileExists(atPath: stateURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: stateURL)
        return try decoder.decode(ProxySnapshot.self, from: data)
    }

    func clear() {
        try? FileManager.default.removeItem(at: stateURL)
    }
}
