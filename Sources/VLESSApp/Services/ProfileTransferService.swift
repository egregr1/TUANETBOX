import Foundation

enum ProfileTransferError: LocalizedError {
    case noProfilesToExport
    case invalidBackupFile
    case invalidImportFile

    var errorDescription: String? {
        switch self {
        case .noProfilesToExport:
            return "There are no profiles to export."
        case .invalidBackupFile:
            return "The selected backup file is not a valid TUANETBOX backup."
        case .invalidImportFile:
            return "The selected file does not contain valid VLESS profile data."
        }
    }
}

final class ProfileTransferService {
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init() {
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func backupData(for profiles: [VLESSProfile]) throws -> Data {
        guard !profiles.isEmpty else {
            throw ProfileTransferError.noProfilesToExport
        }

        return try encoder.encode(ProfileBackupPayload.make(profiles: profiles))
    }

    func profileLinksData(for profiles: [VLESSProfile]) throws -> Data {
        guard !profiles.isEmpty else {
            throw ProfileTransferError.noProfilesToExport
        }

        let content = profiles
            .map(\.rawURL)
            .joined(separator: "\n")
        guard let data = content.data(using: .utf8) else {
            throw ProfileTransferError.invalidImportFile
        }
        return data
    }

    func loadBackup(from data: Data) throws -> [VLESSProfile] {
        if let payload = try? decoder.decode(ProfileBackupPayload.self, from: data) {
            return payload.profiles
        }
        if let legacyProfiles = try? decoder.decode([VLESSProfile].self, from: data) {
            return legacyProfiles
        }
        throw ProfileTransferError.invalidBackupFile
    }

    func loadProfileLinks(from data: Data) throws -> [String] {
        guard let text = String(data: data, encoding: .utf8) else {
            throw ProfileTransferError.invalidImportFile
        }

        let links = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !links.isEmpty else {
            throw ProfileTransferError.invalidImportFile
        }

        return links
    }
}
