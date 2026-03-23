import Foundation

final class ProfileStoreService {
    private let stateURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(appSupportDirectoryName: String = "TUANETBOX") {
        let fm = FileManager.default
        let appSupportURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(appSupportDirectoryName, isDirectory: true)

        self.stateURL = appSupportURL.appendingPathComponent("profiles-state.json")

        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        decoder.dateDecodingStrategy = .iso8601
        encoder.dateEncodingStrategy = .iso8601
    }

    func loadState() throws -> PersistedAppState {
        let fm = FileManager.default
        if !fm.fileExists(atPath: stateURL.path) {
            return .empty
        }

        let data = try Data(contentsOf: stateURL)
        return try decoder.decode(PersistedAppState.self, from: data)
    }

    func saveState(_ state: PersistedAppState) throws {
        let fm = FileManager.default
        let parentDirectory = stateURL.deletingLastPathComponent()
        try fm.createDirectory(at: parentDirectory, withIntermediateDirectories: true)

        let data = try encoder.encode(state)
        try data.write(to: stateURL, options: .atomic)
    }
}
