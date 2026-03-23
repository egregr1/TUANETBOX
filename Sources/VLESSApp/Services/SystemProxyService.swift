import Foundation

struct ProxyEndpointState: Codable {
    let enabled: Bool
    let server: String?
    let port: Int?
}

struct ProxySnapshot: Codable {
    let serviceName: String
    let socks: ProxyEndpointState
    let web: ProxyEndpointState
    let secureWeb: ProxyEndpointState
}

struct ProxyActivationResult {
    let serviceName: String
    let snapshot: ProxySnapshot
}

enum SystemProxyError: LocalizedError {
    case commandFailed(String)
    case activeInterfaceNotFound
    case networkServiceNotFound(String)
    case invalidCommandOutput(String)

    var errorDescription: String? {
        switch self {
        case .commandFailed(let message):
            return "System proxy command failed: \(message)"
        case .activeInterfaceNotFound:
            return "Failed to detect active network interface."
        case .networkServiceNotFound(let iface):
            return "Failed to map active interface '\(iface)' to a macOS network service."
        case .invalidCommandOutput(let details):
            return "Unexpected system command output: \(details)"
        }
    }
}

final class SystemProxyService {
    func enableLocalProxy(socksPort: Int, httpPort: Int) throws -> ProxyActivationResult {
        let serviceName = try activeNetworkServiceName()
        let snapshot = try captureSnapshot(serviceName: serviceName)

        do {
            try runNetworkSetup(["-setsocksfirewallproxy", serviceName, "127.0.0.1", String(socksPort)])
            try runNetworkSetup(["-setsocksfirewallproxystate", serviceName, "on"])

            try runNetworkSetup(["-setwebproxy", serviceName, "127.0.0.1", String(httpPort)])
            try runNetworkSetup(["-setwebproxystate", serviceName, "on"])

            try runNetworkSetup(["-setsecurewebproxy", serviceName, "127.0.0.1", String(httpPort)])
            try runNetworkSetup(["-setsecurewebproxystate", serviceName, "on"])

            // Keep localhost out of proxy loop.
            try runNetworkSetup(["-setproxybypassdomains", serviceName, "localhost", "127.0.0.1"])
        } catch {
            try? restore(from: snapshot)
            throw error
        }

        return ProxyActivationResult(serviceName: serviceName, snapshot: snapshot)
    }

    func restore(from snapshot: ProxySnapshot) throws {
        try apply(state: snapshot.socks, serviceName: snapshot.serviceName, kind: .socks)
        try apply(state: snapshot.web, serviceName: snapshot.serviceName, kind: .web)
        try apply(state: snapshot.secureWeb, serviceName: snapshot.serviceName, kind: .secureWeb)
    }

    func disableManagedProxy(serviceName: String) throws {
        try runNetworkSetup(["-setsocksfirewallproxystate", serviceName, "off"])
        try runNetworkSetup(["-setwebproxystate", serviceName, "off"])
        try runNetworkSetup(["-setsecurewebproxystate", serviceName, "off"])
        try runNetworkSetup(["-setproxybypassdomains", serviceName, "localhost", "127.0.0.1"])
    }

    private func apply(state: ProxyEndpointState, serviceName: String, kind: ProxyKind) throws {
        if state.enabled {
            let server = state.server ?? "127.0.0.1"
            let port = state.port ?? defaultPort(for: kind)

            switch kind {
            case .socks:
                try runNetworkSetup(["-setsocksfirewallproxy", serviceName, server, String(port)])
                try runNetworkSetup(["-setsocksfirewallproxystate", serviceName, "on"])
            case .web:
                try runNetworkSetup(["-setwebproxy", serviceName, server, String(port)])
                try runNetworkSetup(["-setwebproxystate", serviceName, "on"])
            case .secureWeb:
                try runNetworkSetup(["-setsecurewebproxy", serviceName, server, String(port)])
                try runNetworkSetup(["-setsecurewebproxystate", serviceName, "on"])
            }
        } else {
            switch kind {
            case .socks:
                try runNetworkSetup(["-setsocksfirewallproxystate", serviceName, "off"])
            case .web:
                try runNetworkSetup(["-setwebproxystate", serviceName, "off"])
            case .secureWeb:
                try runNetworkSetup(["-setsecurewebproxystate", serviceName, "off"])
            }
        }
    }

    private func captureSnapshot(serviceName: String) throws -> ProxySnapshot {
        let socksRaw = try runNetworkSetup(["-getsocksfirewallproxy", serviceName])
        let webRaw = try runNetworkSetup(["-getwebproxy", serviceName])
        let secureWebRaw = try runNetworkSetup(["-getsecurewebproxy", serviceName])

        return ProxySnapshot(
            serviceName: serviceName,
            socks: try parseProxyEndpointState(from: socksRaw),
            web: try parseProxyEndpointState(from: webRaw),
            secureWeb: try parseProxyEndpointState(from: secureWebRaw)
        )
    }

    private func parseProxyEndpointState(from raw: String) throws -> ProxyEndpointState {
        var enabled = false
        var server: String?
        var port: Int?

        for line in raw.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Enabled:") {
                let value = trimmed.replacingOccurrences(of: "Enabled:", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                enabled = (value == "yes")
            } else if trimmed.hasPrefix("Server:") {
                server = trimmed.replacingOccurrences(of: "Server:", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if trimmed.hasPrefix("Port:") {
                let value = trimmed.replacingOccurrences(of: "Port:", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                port = Int(value)
            }
        }

        return ProxyEndpointState(enabled: enabled, server: server, port: port)
    }

    private func activeNetworkServiceName() throws -> String {
        let routeOutput = try routeDefaultOutput()
        guard let interface = extractValue(named: "interface", fromRouteOutput: routeOutput), !interface.isEmpty else {
            throw SystemProxyError.activeInterfaceNotFound
        }

        if let orderOutput = try? runNetworkSetup(["-listnetworkserviceorder"]) {
            if let byInterface = mapInterfaceToServiceName(from: orderOutput, interface: interface) {
                return byInterface
            }
        }

        let servicesOutput = try runNetworkSetup(["-listallnetworkservices"])
        if let firstEnabled = servicesOutput
            .split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty && !$0.hasPrefix("An asterisk") && !$0.hasPrefix("*") }) {
            return firstEnabled
        }

        throw SystemProxyError.networkServiceNotFound(interface)
    }

    private func mapInterfaceToServiceName(from orderOutput: String, interface: String) -> String? {
        var currentService: String?

        for rawLine in orderOutput.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.first == "(",
               line.contains(")"),
               line.contains("Device:") == false,
               let serviceLine = parseServiceLine(line) {
                currentService = serviceLine
                continue
            }

            guard line.contains("Device:") else { continue }
            guard let currentService else { continue }

            if let devicePart = line.components(separatedBy: "Device:").dropFirst().first {
                let device = devicePart
                    .replacingOccurrences(of: ")", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if device == interface {
                    return currentService
                }
            }
        }

        return nil
    }

    private func parseServiceLine(_ line: String) -> String? {
        guard let closing = line.firstIndex(of: ")") else {
            return nil
        }
        let nameStart = line.index(after: closing)
        let service = line[nameStart...].trimmingCharacters(in: .whitespacesAndNewlines)
        return service.isEmpty ? nil : service
    }

    private func extractValue(named key: String, fromRouteOutput output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("\(key):") {
                return trimmed.replacingOccurrences(of: "\(key):", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    @discardableResult
    private func runNetworkSetup(_ arguments: [String]) throws -> String {
        try runCommand(executable: "/usr/sbin/networksetup", arguments: arguments)
    }

    private func routeDefaultOutput() throws -> String {
        if let output = try? runCommand(executable: "/sbin/route", arguments: ["-n", "get", "default"]) {
            return output
        }
        return try runCommand(executable: "/usr/sbin/route", arguments: ["-n", "get", "default"])
    }

    @discardableResult
    private func runCommand(executable: String, arguments: [String]) throws -> String {
        let process = Process()
        let stdout = Pipe()
        let stderr = Pipe()

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
        } catch {
            throw SystemProxyError.commandFailed("\(executable) \(arguments.joined(separator: " ")): \(error.localizedDescription)")
        }

        process.waitUntilExit()

        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()
        let outText = String(data: outData, encoding: .utf8) ?? ""
        let errText = String(data: errData, encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            let message = errText.isEmpty ? outText : errText
            throw SystemProxyError.commandFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        return outText
    }

    private func defaultPort(for kind: ProxyKind) -> Int {
        switch kind {
        case .socks:
            return 10808
        case .web, .secureWeb:
            return 10809
        }
    }
}

private enum ProxyKind {
    case socks
    case web
    case secureWeb
}
