import Foundation
import Darwin

final class ConnectionDiagnosticsService {
    func collectDiagnostics(
        for profile: VLESSProfile?,
        includeProxyPublicIP: Bool,
        localHTTPProxyPort: Int
    ) -> ConnectionDiagnostics {
        var diagnostics = ConnectionDiagnostics.empty
        diagnostics.updatedAt = Date()

        if let profile {
            diagnostics.serverAddress = "\(profile.address):\(profile.port)"
            diagnostics.serverResolvedIP = resolveIPAddress(for: profile.address)
            diagnostics.pingMilliseconds = ping(host: profile.address)
        }

        diagnostics.localIPAddress = primaryLocalIPAddress()
        diagnostics.publicIPAddress = fetchPublicIPAddress(proxyURL: nil)

        if includeProxyPublicIP {
            diagnostics.proxiedPublicIPAddress = fetchPublicIPAddress(
                proxyURL: "http://127.0.0.1:\(localHTTPProxyPort)"
            )
        }

        if diagnostics.serverResolvedIP == nil && diagnostics.pingMilliseconds == nil && profile != nil {
            diagnostics.errorMessage = "Failed to resolve and ping selected server."
        }

        return diagnostics
    }

    private func resolveIPAddress(for host: String) -> String? {
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: AF_UNSPEC,
            ai_socktype: SOCK_STREAM,
            ai_protocol: IPPROTO_TCP,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )

        var resultPointer: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, nil, &hints, &resultPointer)
        guard status == 0, let firstResult = resultPointer else {
            return nil
        }
        defer { freeaddrinfo(firstResult) }

        var current: UnsafeMutablePointer<addrinfo>? = firstResult
        while let entry = current {
            if let ip = numericHost(from: entry.pointee.ai_addr, family: entry.pointee.ai_family) {
                return ip
            }
            current = entry.pointee.ai_next
        }

        return nil
    }

    private func numericHost(from socketAddress: UnsafeMutablePointer<sockaddr>?, family: Int32) -> String? {
        guard let socketAddress else { return nil }

        var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let length: socklen_t = family == AF_INET6
            ? socklen_t(MemoryLayout<sockaddr_in6>.size)
            : socklen_t(MemoryLayout<sockaddr_in>.size)

        let status = getnameinfo(
            socketAddress,
            length,
            &hostBuffer,
            socklen_t(hostBuffer.count),
            nil,
            0,
            NI_NUMERICHOST
        )

        guard status == 0 else { return nil }
        return String(cString: hostBuffer)
    }

    private func ping(host: String) -> Double? {
        let process = Process()
        let stdout = Pipe()
        let stderr = Pipe()

        process.executableURL = URL(fileURLWithPath: "/sbin/ping")
        process.arguments = ["-c", "1", "-t", "3", "-n", host]
        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
        } catch {
            return nil
        }

        process.waitUntilExit()

        let output = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard process.terminationStatus == 0 else { return nil }

        let pattern = #"time=([0-9]+(?:\.[0-9]+)?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }
        let range = NSRange(output.startIndex..<output.endIndex, in: output)
        guard let match = regex.firstMatch(in: output, range: range),
              let captureRange = Range(match.range(at: 1), in: output) else {
            return nil
        }

        return Double(output[captureRange])
    }

    private func primaryLocalIPAddress() -> String? {
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0, let firstAddress = addresses else {
            return nil
        }
        defer { freeifaddrs(firstAddress) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = firstAddress
        while let interface = pointer?.pointee {
            defer { pointer = interface.ifa_next }

            let flags = Int32(interface.ifa_flags)
            let running = (flags & IFF_UP) == IFF_UP && (flags & IFF_RUNNING) == IFF_RUNNING
            let loopback = (flags & IFF_LOOPBACK) == IFF_LOOPBACK
            guard running, !loopback, let address = interface.ifa_addr else { continue }

            let family = address.pointee.sa_family
            guard family == UInt8(AF_INET) || family == UInt8(AF_INET6) else { continue }
            guard let name = String(validatingUTF8: interface.ifa_name),
                  name.hasPrefix("en") || name.hasPrefix("bridge") || name.hasPrefix("utun") else {
                continue
            }

            var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let length = family == UInt8(AF_INET6)
                ? socklen_t(MemoryLayout<sockaddr_in6>.size)
                : socklen_t(MemoryLayout<sockaddr_in>.size)

            let status = getnameinfo(
                address,
                length,
                &hostBuffer,
                socklen_t(hostBuffer.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            if status == 0 {
                return String(cString: hostBuffer)
            }
        }

        return nil
    }

    private func fetchPublicIPAddress(proxyURL: String?) -> String? {
        let process = Process()
        let stdout = Pipe()
        let stderr = Pipe()

        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")

        var arguments = ["--silent", "--show-error", "--max-time", "8"]
        if let proxyURL {
            arguments += ["--proxy", proxyURL]
        } else {
            arguments += ["--noproxy", "*"]
        }
        arguments.append("https://api.ipify.org")

        process.arguments = arguments
        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
        } catch {
            return nil
        }

        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }

        let output = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let output, !output.isEmpty else { return nil }
        return output
    }
}
