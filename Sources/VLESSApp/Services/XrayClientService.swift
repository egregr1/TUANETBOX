import Foundation
import Darwin

struct ParsedVLESSResult {
    let profile: VLESSProfile
    let warnings: [String]
}

struct GeneratedXrayConfig {
    let data: Data
    let warnings: [String]
}

enum VLESSServiceError: LocalizedError {
    case invalidScheme
    case missingUserID
    case invalidUserID
    case missingAddress
    case invalidPort
    case xrayBinaryNotFound
    case xrayAlreadyRunning
    case failedToWriteConfig(String)
    case failedToStartXray(String)

    var errorDescription: String? {
        switch self {
        case .invalidScheme:
            return "URL must start with vless://"
        case .missingUserID:
            return "VLESS URL is missing user id"
        case .invalidUserID:
            return "VLESS user id must be a valid UUID"
        case .missingAddress:
            return "VLESS URL is missing server address"
        case .invalidPort:
            return "VLESS URL has an invalid port"
        case .xrayBinaryNotFound:
            return "Xray binary not found. Place it at ~/Library/Application Support/TUANETBOX/bin/xray or set XRAY_EXECUTABLE."
        case .xrayAlreadyRunning:
            return "Xray is already running"
        case .failedToWriteConfig(let details):
            return "Failed to write Xray config: \(details)"
        case .failedToStartXray(let details):
            return "Failed to start Xray: \(details)"
        }
    }
}

final class XrayClientService {
    var onLog: ((String) -> Void)?
    var onStateChange: ((ConnectionState) -> Void)?

    private let queue = DispatchQueue(label: "XrayClientService.queue")

    private var process: Process?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var activeConfigURL: URL?
    private var expectedStop = false

    private let supportedQueryKeys: Set<String> = [
        "security", "type", "network", "sni", "servername", "flow", "path", "host", "servicename",
        "encryption", "allowinsecure", "alpn", "fp", "pbk", "sid", "spx", "authority",
        "mode", "packetencoding", "headertype", "seed", "quicsecurity", "key"
    ]

    func parseVLESSURL(_ raw: String) throws -> ParsedVLESSResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "vless" else {
            throw VLESSServiceError.invalidScheme
        }

        guard let userID = components.user, !userID.isEmpty else {
            throw VLESSServiceError.missingUserID
        }
        guard UUID(uuidString: userID) != nil else {
            throw VLESSServiceError.invalidUserID
        }

        guard let host = components.host, !host.isEmpty else {
            throw VLESSServiceError.missingAddress
        }

        guard let port = components.port, (1...65535).contains(port) else {
            throw VLESSServiceError.invalidPort
        }

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name.lowercased()] = item.value ?? ""
        }

        var warnings: [String] = []
        let unsupported = query.filter { !supportedQueryKeys.contains($0.key) }
        if !unsupported.isEmpty {
            let keys = unsupported.keys.sorted().joined(separator: ", ")
            warnings.append("Imported with unsupported parameters: \(keys)")
        }

        let fragmentName = components.fragment?.removingPercentEncoding
        let name = (fragmentName?.isEmpty == false) ? fragmentName! : "\(host):\(port)"

        let pathFromQuery = query["path"]
        let pathFromURL: String? = {
            let p = components.percentEncodedPath
            if p.isEmpty || p == "/" {
                return nil
            }
            return p.removingPercentEncoding ?? p
        }()

        let allowInsecure = Self.boolValue(from: query["allowinsecure"]) ?? false
        let alpn = (query["alpn"] ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let profile = VLESSProfile(
            id: UUID(),
            name: name,
            rawURL: trimmed,
            userID: userID,
            address: host,
            port: port,
            encryption: query["encryption"] ?? "none",
            security: query["security"] ?? "none",
            transport: query["type"] ?? query["network"] ?? "tcp",
            sni: query["sni"] ?? query["servername"],
            flow: query["flow"],
            path: pathFromQuery ?? pathFromURL,
            hostHeader: query["host"],
            serviceName: query["servicename"],
            allowInsecure: allowInsecure,
            alpn: alpn,
            fingerprint: query["fp"],
            realityPublicKey: query["pbk"],
            realityShortID: query["sid"],
            realitySpiderX: query["spx"],
            extraParameters: unsupported,
            createdAt: Date()
        )

        if profile.encryption.lowercased() != "none" {
            warnings.append("VLESS encryption is usually 'none'. Imported value: \(profile.encryption)")
        }

        if (profile.security.lowercased() == "tls" || profile.security.lowercased() == "reality"),
           profile.flow?.isEmpty != false {
            warnings.append("Profile has no flow parameter. Browsers may have worse compatibility with YouTube/HTTP3 traffic than Vision-based profiles.")
        }

        return ParsedVLESSResult(profile: profile, warnings: warnings)
    }

    func generateXrayConfig(for profile: VLESSProfile, socksPort: Int = 10808, httpPort: Int = 10809) throws -> GeneratedXrayConfig {
        var warnings: [String] = []

        if !profile.extraParameters.isEmpty {
            warnings.append("Some parameters were imported but are not mapped in this MVP config generator.")
        }

        let transport = normalizedTransport(profile.transport, warnings: &warnings)
        var streamSettings: [String: Any] = [
            "network": transport,
            "security": normalizedSecurity(profile.security, warnings: &warnings)
        ]

        let security = (streamSettings["security"] as? String) ?? "none"
        switch security {
        case "tls":
            var tlsSettings: [String: Any] = [
                "allowInsecure": profile.allowInsecure,
                "serverName": profile.sni ?? profile.address
            ]
            if !profile.alpn.isEmpty {
                tlsSettings["alpn"] = profile.alpn
            }
            if let fingerprint = nonEmpty(profile.fingerprint) {
                tlsSettings["fingerprint"] = fingerprint
            }
            streamSettings["tlsSettings"] = tlsSettings

        case "reality":
            var realitySettings: [String: Any] = [
                "serverName": profile.sni ?? profile.address,
                "show": false
            ]
            if let fingerprint = nonEmpty(profile.fingerprint) {
                realitySettings["fingerprint"] = fingerprint
            } else {
                realitySettings["fingerprint"] = "chrome"
                warnings.append("REALITY fingerprint was missing. Defaulted to 'chrome'.")
            }
            if let publicKey = nonEmpty(profile.realityPublicKey) {
                realitySettings["publicKey"] = publicKey
            } else {
                warnings.append("REALITY public key (pbk) missing. Connection may fail.")
            }
            if let shortID = nonEmpty(profile.realityShortID) {
                realitySettings["shortId"] = shortID
            }
            if let spiderX = nonEmpty(profile.realitySpiderX) {
                realitySettings["spiderX"] = spiderX
            }
            streamSettings["realitySettings"] = realitySettings

        default:
            break
        }

        switch transport {
        case "ws":
            var wsSettings: [String: Any] = [
                "path": nonEmpty(profile.path) ?? "/"
            ]
            if let hostHeader = nonEmpty(profile.hostHeader) {
                wsSettings["headers"] = ["Host": hostHeader]
            }
            streamSettings["wsSettings"] = wsSettings

        case "grpc":
            var grpcSettings: [String: Any] = [
                "serviceName": nonEmpty(profile.serviceName) ?? nonEmpty(profile.path) ?? "grpc"
            ]
            if let authority = nonEmpty(profile.extraParameters["authority"]) {
                grpcSettings["authority"] = authority
            }
            if let mode = nonEmpty(profile.extraParameters["mode"]) {
                grpcSettings["multiMode"] = (mode.lowercased() == "multi")
            }
            streamSettings["grpcSettings"] = grpcSettings

        case "httpupgrade":
            var httpUpgradeSettings: [String: Any] = [:]
            if let path = nonEmpty(profile.path) {
                httpUpgradeSettings["path"] = path
            }
            if let host = nonEmpty(profile.hostHeader) {
                httpUpgradeSettings["host"] = host
            }
            streamSettings["httpupgradeSettings"] = httpUpgradeSettings

        case "splithttp":
            var splitHttpSettings: [String: Any] = [:]
            if let path = nonEmpty(profile.path) {
                splitHttpSettings["path"] = path
            }
            if let host = nonEmpty(profile.hostHeader) {
                splitHttpSettings["host"] = host
            }
            streamSettings["splithttpSettings"] = splitHttpSettings

        case "tcp":
            if let headerType = nonEmpty(profile.extraParameters["headertype"]) {
                streamSettings["tcpSettings"] = ["header": ["type": headerType]]
            }

        case "kcp", "quic", "http":
            warnings.append("Transport '\(transport)' has partial support in this MVP. Advanced stream settings were not generated.")

        default:
            break
        }

        var user: [String: Any] = [
            "id": profile.userID,
            "encryption": profile.encryption
        ]
        if let flow = nonEmpty(profile.flow) {
            user["flow"] = flow
        }

        let config: [String: Any] = [
            "log": [
                "loglevel": "info"
            ],
            "inbounds": [
                [
                    "tag": "socks-in",
                    "port": socksPort,
                    "listen": "127.0.0.1",
                    "protocol": "socks",
                    "settings": [
                        "auth": "noauth",
                        "udp": true
                    ],
                    "sniffing": [
                        "enabled": true,
                        "destOverride": ["http", "tls", "quic"]
                    ]
                ],
                [
                    "tag": "http-in",
                    "port": httpPort,
                    "listen": "127.0.0.1",
                    "protocol": "http",
                    "settings": [:],
                    "sniffing": [
                        "enabled": true,
                        "destOverride": ["http", "tls", "quic"]
                    ]
                ]
            ],
            "outbounds": [
                [
                    "tag": "proxy",
                    "protocol": "vless",
                    "settings": [
                        "vnext": [
                            [
                                "address": profile.address,
                                "port": profile.port,
                                "users": [user]
                            ]
                        ]
                    ],
                    "streamSettings": streamSettings
                ],
                [
                    "tag": "direct",
                    "protocol": "freedom"
                ],
                [
                    "tag": "block",
                    "protocol": "blackhole"
                ]
            ],
            "routing": [
                "domainStrategy": "AsIs",
                "rules": []
            ]
        ]

        let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
        return GeneratedXrayConfig(data: data, warnings: warnings)
    }

    func connect(profile: VLESSProfile) throws {
        try queue.sync {
            if process?.isRunning == true {
                throw VLESSServiceError.xrayAlreadyRunning
            }

            expectedStop = false
            dispatchState(.connecting)

            let generatedConfig = try generateXrayConfig(for: profile)
            for warning in generatedConfig.warnings {
                dispatchLog("[warning] \(warning)")
            }

            let configURL: URL
            do {
                configURL = try writeTemporaryConfig(generatedConfig.data)
            } catch {
                throw VLESSServiceError.failedToWriteConfig(error.localizedDescription)
            }

            guard let executableURL = try resolveXrayExecutable() else {
                throw VLESSServiceError.xrayBinaryNotFound
            }
            try makeExecutableIfNeeded(executableURL)

            let process = Process()
            let stdout = Pipe()
            let stderr = Pipe()

            process.executableURL = executableURL
            process.arguments = ["run", "-c", configURL.path]
            process.standardOutput = stdout
            process.standardError = stderr

            stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                self?.dispatchDataAsLog(data)
            }

            stderr.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                self?.dispatchDataAsLog(data)
            }

            process.terminationHandler = { [weak self] terminatedProcess in
                self?.queue.async {
                    self?.handleTermination(of: terminatedProcess)
                }
            }

            do {
                try process.run()
            } catch {
                cleanupResources(configURL: configURL, stdout: stdout, stderr: stderr)
                throw VLESSServiceError.failedToStartXray(error.localizedDescription)
            }

            self.process = process
            self.stdoutPipe = stdout
            self.stderrPipe = stderr
            self.activeConfigURL = configURL

            dispatchLog("[system] Xray started (pid: \(process.processIdentifier))")
            dispatchLog("[system] Local SOCKS5 proxy: 127.0.0.1:10808")
            dispatchLog("[system] Local HTTP proxy: 127.0.0.1:10809")
            dispatchState(.connected)

            // TODO: Replace subprocess lifecycle with Network Extension tunnel management
            // when moving from local proxy MVP to full system VPN mode.
        }
    }

    func disconnect() {
        queue.async {
            guard let process = self.process else {
                self.dispatchState(.disconnected)
                return
            }

            self.expectedStop = true
            self.dispatchState(.disconnecting)
            self.dispatchLog("[system] Stopping Xray...")

            if process.isRunning {
                process.terminate()
                DispatchQueue.global().asyncAfter(deadline: .now() + 2.0) {
                    if process.isRunning {
                        kill(process.processIdentifier, SIGKILL)
                    }
                }
            } else {
                self.handleTermination(of: process)
            }

            // TODO: Future Network Extension cleanup should happen here once integrated.
        }
    }

    private func handleTermination(of terminatedProcess: Process) {
        let status = terminatedProcess.terminationStatus
        let wasExpectedStop = expectedStop
        expectedStop = false

        cleanupProcessArtifacts()

        if wasExpectedStop {
            dispatchLog("[system] Xray stopped")
            dispatchState(.disconnected)
            return
        }

        if status == 0 {
            dispatchLog("[system] Xray exited")
            dispatchState(.disconnected)
        } else {
            dispatchLog("[error] Xray exited with status \(status)")
            dispatchState(.failed("Xray exited with status \(status)"))
        }
    }

    private func cleanupProcessArtifacts() {
        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        stderrPipe?.fileHandleForReading.readabilityHandler = nil

        let configURL = activeConfigURL

        process = nil
        stdoutPipe = nil
        stderrPipe = nil
        activeConfigURL = nil

        if let configURL {
            try? FileManager.default.removeItem(at: configURL)
        }
    }

    private func cleanupResources(configURL: URL, stdout: Pipe, stderr: Pipe) {
        stdout.fileHandleForReading.readabilityHandler = nil
        stderr.fileHandleForReading.readabilityHandler = nil
        try? FileManager.default.removeItem(at: configURL)
    }

    private func writeTemporaryConfig(_ data: Data) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TUANETBOX", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let fileURL = dir.appendingPathComponent("xray-\(UUID().uuidString).json")
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    private func resolveXrayExecutable() throws -> URL? {
        let fm = FileManager.default

        if let envPath = ProcessInfo.processInfo.environment["XRAY_EXECUTABLE"], !envPath.isEmpty {
            let envURL = URL(fileURLWithPath: envPath)
            if fm.fileExists(atPath: envURL.path) {
                return envURL
            }
        }

        for installedURL in appSupportXrayCandidates() where fm.fileExists(atPath: installedURL.path) {
            return installedURL
        }

        for bundledURL in bundledXrayCandidates() where fm.fileExists(atPath: bundledURL.path) {
            return try installBundledXray(from: bundledURL)
        }

        return nil
    }

    private func bundledXrayCandidates() -> [URL] {
        var candidates: [URL] = []

        if let resourceRoot = Bundle.module.resourceURL {
            candidates.append(resourceRoot.appendingPathComponent("xray/xray"))
            candidates.append(resourceRoot.appendingPathComponent("Resources/xray/xray"))
            candidates.append(resourceRoot.appendingPathComponent("xray"))
        }

        if let resourceRoot = Bundle.main.resourceURL {
            candidates.append(resourceRoot.appendingPathComponent("xray/xray"))
            candidates.append(resourceRoot.appendingPathComponent("Resources/xray/xray"))
            candidates.append(resourceRoot.appendingPathComponent("xray"))
        }

        return candidates
    }

    private func appSupportXrayCandidates() -> [URL] {
        let fm = FileManager.default
        let baseDirectory = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

        return [
            baseDirectory.appendingPathComponent("TUANETBOX", isDirectory: true),
            baseDirectory.appendingPathComponent("VLESSApp", isDirectory: true)
        ].map {
            $0.appendingPathComponent("bin", isDirectory: true)
                .appendingPathComponent("xray")
        }
    }

    private func installBundledXray(from sourceURL: URL) throws -> URL {
        let destinationURL = appSupportXrayCandidates().first!
        let destinationDirectory = destinationURL.deletingLastPathComponent()
        let fm = FileManager.default

        try fm.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        if fm.fileExists(atPath: destinationURL.path) {
            try? fm.removeItem(at: destinationURL)
        }

        try fm.copyItem(at: sourceURL, to: destinationURL)
        try makeExecutableIfNeeded(destinationURL)
        clearExtendedAttributes(at: destinationURL)
        dispatchLog("[system] Installed bundled Xray to Application Support.")
        return destinationURL
    }

    private func makeExecutableIfNeeded(_ url: URL) throws {
        let fm = FileManager.default
        if fm.isExecutableFile(atPath: url.path) {
            return
        }
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    private func clearExtendedAttributes(at url: URL) {
        let path = url.path
        removexattr(path, "com.apple.quarantine", 0)
        removexattr(path, "com.apple.provenance", 0)
        removexattr(path, "com.apple.FinderInfo", 0)
        removexattr(path, "com.apple.fileprovider.fpfs#P", 0)
    }

    private func dispatchDataAsLog(_ data: Data) {
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            return
        }

        let lines = text
            .split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        if lines.isEmpty {
            dispatchLog(text)
            return
        }

        for line in lines {
            dispatchLog(line)
        }
    }

    private func dispatchLog(_ text: String) {
        DispatchQueue.main.async {
            self.onLog?(text)
        }
    }

    private func dispatchState(_ state: ConnectionState) {
        DispatchQueue.main.async {
            self.onStateChange?(state)
        }
    }

    private func normalizedTransport(_ transport: String, warnings: inout [String]) -> String {
        switch transport.lowercased() {
        case "tcp", "raw":
            return "tcp"
        case "ws", "grpc", "httpupgrade", "splithttp", "kcp", "quic", "http":
            return transport.lowercased()
        default:
            warnings.append("Unsupported transport '\(transport)'. Falling back to tcp.")
            return "tcp"
        }
    }

    private func normalizedSecurity(_ security: String, warnings: inout [String]) -> String {
        switch security.lowercased() {
        case "none", "tls", "reality":
            return security.lowercased()
        default:
            warnings.append("Unsupported security '\(security)'. Falling back to none.")
            return "none"
        }
    }

    private static func boolValue(from raw: String?) -> Bool? {
        guard let raw else { return nil }
        switch raw.lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return nil
        }
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
