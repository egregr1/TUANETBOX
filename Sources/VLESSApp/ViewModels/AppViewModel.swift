import AppKit
import Foundation

@MainActor
final class AppViewModel: ObservableObject {
    @Published var importURLText = ""
    @Published var profiles: [VLESSProfile] = []
    @Published var selectedProfileID: UUID? {
        didSet {
            if oldValue != selectedProfileID {
                refreshDiagnostics()
            }
        }
    }

    @Published var proxyMode: ProxyMode = .system {
        didSet {
            guard oldValue != proxyMode else { return }
            applyProxyModeWhileConnected()
            persistState()
        }
    }
    @Published var launchAtLoginEnabled = false

    @Published private(set) var connectionState: ConnectionState = .disconnected
    @Published private(set) var connectedProfileID: UUID?
    @Published private(set) var lastUsedProfileID: UUID?
    @Published private(set) var systemProxyStatusLine = "System proxy: Off"
    @Published private(set) var diagnostics = ConnectionDiagnostics.empty
    @Published private(set) var isRefreshingDiagnostics = false

    @Published private(set) var logs: [String] = []
    @Published var alertMessage: String?

    private let profileStore: ProfileStoreService
    private let xrayService: XrayClientService
    private let systemProxyService: SystemProxyService
    private let diagnosticsService: ConnectionDiagnosticsService
    private let launchAtLoginService: LaunchAtLoginService

    private let localSocksPort = 10808
    private let localHTTPPort = 10809

    private var proxySnapshot: ProxySnapshot?
    private var systemProxyEnabledByApp = false
    private var diagnosticsTask: Task<Void, Never>?

    init(
        profileStore: ProfileStoreService = ProfileStoreService(),
        xrayService: XrayClientService = XrayClientService(),
        systemProxyService: SystemProxyService = SystemProxyService(),
        diagnosticsService: ConnectionDiagnosticsService = ConnectionDiagnosticsService(),
        launchAtLoginService: LaunchAtLoginService = LaunchAtLoginService()
    ) {
        self.profileStore = profileStore
        self.xrayService = xrayService
        self.systemProxyService = systemProxyService
        self.diagnosticsService = diagnosticsService
        self.launchAtLoginService = launchAtLoginService

        bindServiceCallbacks()
        loadPersistedState()
        syncLaunchAtLoginState()
        refreshDiagnostics()
    }

    var canConnect: Bool {
        selectedProfile != nil && connectionState != .connecting && connectionState != .connected
    }

    var canDisconnect: Bool {
        connectionState == .connecting || connectionState == .connected || connectionState == .disconnecting
    }

    var selectedProfile: VLESSProfile? {
        guard let selectedProfileID else { return nil }
        return profiles.first(where: { $0.id == selectedProfileID })
    }

    var connectedProfileName: String {
        guard let connectedProfileID,
              let profile = profiles.first(where: { $0.id == connectedProfileID }) else {
            return "None"
        }
        return profile.name
    }

    var statusLine: String {
        connectionState.displayText
    }

    var proxyModeStatusText: String {
        proxyMode.statusText
    }

    var logsText: String {
        logs.joined(separator: "\n")
    }

    func importProfileFromText() {
        let input = importURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else {
            alertMessage = "Paste a VLESS URL first."
            return
        }

        do {
            let result = try xrayService.parseVLESSURL(input)
            if isDuplicate(profile: result.profile) {
                alertMessage = "A matching profile already exists."
                return
            }

            profiles.insert(result.profile, at: 0)
            selectedProfileID = result.profile.id
            appendLog("[system] Imported profile '\(result.profile.name)'.")

            for warning in result.warnings {
                appendLog("[warning] \(warning)")
            }

            importURLText = ""
            persistState()
            refreshDiagnostics()
        } catch {
            alertMessage = error.localizedDescription
            appendLog("[error] Import failed: \(error.localizedDescription)")
        }
    }

    func pasteImportURLFromClipboard() {
        let pasteboard = NSPasteboard.general
        guard let text = pasteboard.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            alertMessage = "Clipboard is empty."
            return
        }

        importURLText = text
        appendLog("[system] Pasted VLESS URL from clipboard.")
    }

    func removeSelectedProfile() {
        guard let selectedProfile else { return }

        if connectedProfileID == selectedProfile.id {
            disconnect()
        }

        profiles.removeAll { $0.id == selectedProfile.id }
        if selectedProfileID == selectedProfile.id {
            selectedProfileID = profiles.first?.id
        }
        if lastUsedProfileID == selectedProfile.id {
            lastUsedProfileID = nil
        }

        appendLog("[system] Removed profile '\(selectedProfile.name)'.")
        persistState()
        refreshDiagnostics()
    }

    func connectSelectedProfile() {
        guard let profile = selectedProfile else {
            alertMessage = "Select a profile first."
            return
        }
        connect(profile)
    }

    func connectLastUsedProfile() {
        guard let lastUsedProfileID,
              let profile = profiles.first(where: { $0.id == lastUsedProfileID }) else {
            alertMessage = "No last used profile available."
            return
        }

        selectedProfileID = profile.id
        connect(profile)
    }

    func selectProfile(_ profileID: UUID) {
        selectedProfileID = profileID
    }

    func connectProfile(_ profileID: UUID) {
        guard let profile = profiles.first(where: { $0.id == profileID }) else { return }
        selectedProfileID = profileID
        connect(profile)
    }

    func disconnect() {
        restoreSystemProxyIfNeeded(trigger: "disconnect")
        xrayService.disconnect()
    }

    func clearLogs() {
        logs.removeAll(keepingCapacity: false)
    }

    func copyLogsToClipboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(logsText, forType: .string)
        appendLog("[system] Logs copied to clipboard.")
    }

    func refreshDiagnostics() {
        let selectedProfile = self.selectedProfile
        let probeProxy = connectionState == .connected

        diagnosticsTask?.cancel()
        isRefreshingDiagnostics = true

        diagnosticsTask = Task.detached(priority: .utility) { [diagnosticsService, localHTTPPort] in
            let snapshot = diagnosticsService.collectDiagnostics(
                for: selectedProfile,
                includeProxyPublicIP: probeProxy,
                localHTTPProxyPort: localHTTPPort
            )

            guard !Task.isCancelled else { return }

            await MainActor.run {
                self.diagnostics = snapshot
                self.isRefreshingDiagnostics = false
            }
        }
    }

    func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(enabled)
            launchAtLoginEnabled = enabled
            persistState()
            appendLog("[system] Launch at login \(enabled ? "enabled" : "disabled").")
        } catch {
            launchAtLoginEnabled = launchAtLoginService.isEnabled()
            alertMessage = error.localizedDescription
            appendLog("[error] \(error.localizedDescription)")
        }
    }

    private func connect(_ profile: VLESSProfile) {
        guard canConnect else { return }

        do {
            try xrayService.connect(profile: profile)
            connectedProfileID = profile.id
            lastUsedProfileID = profile.id
            persistState()

            if proxyMode == .system {
                do {
                    let activation = try systemProxyService.enableLocalProxy(
                        socksPort: localSocksPort,
                        httpPort: localHTTPPort
                    )
                    proxySnapshot = activation.snapshot
                    systemProxyEnabledByApp = true
                    systemProxyStatusLine = "System proxy: On (\(activation.serviceName))"
                    appendLog("[system] System proxy enabled for '\(activation.serviceName)'.")
                    refreshDiagnostics()
                } catch {
                    connectedProfileID = nil
                    systemProxyStatusLine = "System proxy: Error"
                    appendLog("[error] Failed to enable system proxy: \(error.localizedDescription)")
                    alertMessage = "Xray started, but system proxy could not be enabled. Connection was stopped. Error: \(error.localizedDescription)"
                    xrayService.disconnect()
                }
            } else {
                systemProxyStatusLine = "System proxy: Off (manual mode)"
                appendLog("[system] Manual proxy mode: use 127.0.0.1:\(localSocksPort) or 127.0.0.1:\(localHTTPPort).")
                refreshDiagnostics()
            }
        } catch {
            connectedProfileID = nil
            alertMessage = error.localizedDescription
            appendLog("[error] Connection failed: \(error.localizedDescription)")
        }
    }

    private func bindServiceCallbacks() {
        xrayService.onLog = { [weak self] line in
            guard let self else { return }
            self.appendLog(line)
        }

        xrayService.onStateChange = { [weak self] state in
            guard let self else { return }
            self.connectionState = state

            switch state {
            case .connected:
                if connectedProfileID == nil {
                    connectedProfileID = selectedProfileID
                }
                refreshDiagnostics()
            case .disconnected:
                connectedProfileID = nil
                restoreSystemProxyIfNeeded(trigger: "xray stopped")
                if !systemProxyEnabledByApp && proxySnapshot == nil && proxyMode == .system {
                    systemProxyStatusLine = "System proxy: Off"
                }
                refreshDiagnostics()
            case .failed:
                connectedProfileID = nil
                restoreSystemProxyIfNeeded(trigger: "xray failure")
                if !systemProxyEnabledByApp && proxySnapshot == nil {
                    systemProxyStatusLine = "System proxy: Off"
                }
                refreshDiagnostics()
            case .connecting, .disconnecting:
                break
            }
        }
    }

    private func restoreSystemProxyIfNeeded(trigger: String) {
        guard systemProxyEnabledByApp, let proxySnapshot else {
            return
        }

        do {
            try systemProxyService.restore(from: proxySnapshot)
            appendLog("[system] Restored previous system proxy settings (\(trigger)).")
            systemProxyStatusLine = "System proxy: Restored (\(proxySnapshot.serviceName))"
        } catch {
            appendLog("[error] Failed to restore previous system proxy settings: \(error.localizedDescription)")
            alertMessage = "Failed to restore previous system proxy settings: \(error.localizedDescription)"
            systemProxyStatusLine = "System proxy: Restore failed"
        }

        systemProxyEnabledByApp = false
        self.proxySnapshot = nil
    }

    private func appendLog(_ line: String) {
        logs.append(LogTimestamp.line(line))
        if logs.count > 500 {
            logs.removeFirst(logs.count - 500)
        }
    }

    private func loadPersistedState() {
        do {
            let state = try profileStore.loadState()
            profiles = state.profiles
            lastUsedProfileID = state.lastUsedProfileID
            proxyMode = state.proxyMode
            launchAtLoginEnabled = state.launchAtLoginEnabled
            selectedProfileID = state.lastUsedProfileID ?? state.profiles.first?.id
            appendLog("[system] Loaded \(profiles.count) saved profile(s).")
        } catch {
            appendLog("[error] Failed to load saved profiles: \(error.localizedDescription)")
        }
    }

    private func persistState() {
        let state = PersistedAppState(
            profiles: profiles,
            lastUsedProfileID: lastUsedProfileID,
            proxyMode: proxyMode,
            launchAtLoginEnabled: launchAtLoginEnabled
        )
        do {
            try profileStore.saveState(state)
        } catch {
            appendLog("[error] Failed to persist profiles: \(error.localizedDescription)")
        }
    }

    private func syncLaunchAtLoginState() {
        launchAtLoginEnabled = launchAtLoginService.isEnabled()
    }

    private func applyProxyModeWhileConnected() {
        guard connectionState == .connected else {
            systemProxyStatusLine = proxyMode == .system ? "System proxy: Off" : "System proxy: Off (manual mode)"
            return
        }

        switch proxyMode {
        case .system:
            guard !systemProxyEnabledByApp else { return }
            do {
                let activation = try systemProxyService.enableLocalProxy(
                    socksPort: localSocksPort,
                    httpPort: localHTTPPort
                )
                proxySnapshot = activation.snapshot
                systemProxyEnabledByApp = true
                systemProxyStatusLine = "System proxy: On (\(activation.serviceName))"
                appendLog("[system] System proxy enabled for '\(activation.serviceName)' after mode switch.")
            } catch {
                systemProxyStatusLine = "System proxy: Error"
                alertMessage = "Failed to enable system proxy after mode switch: \(error.localizedDescription)"
                appendLog("[error] Failed to enable system proxy after mode switch: \(error.localizedDescription)")
            }
        case .manual:
            restoreSystemProxyIfNeeded(trigger: "mode switch")
            systemProxyStatusLine = "System proxy: Off (manual mode)"
            appendLog("[system] Manual proxy mode: use 127.0.0.1:\(localSocksPort) or 127.0.0.1:\(localHTTPPort).")
        }

        refreshDiagnostics()
    }

    private func isDuplicate(profile: VLESSProfile) -> Bool {
        profiles.contains(where: {
            $0.userID == profile.userID &&
            $0.address == profile.address &&
            $0.port == profile.port &&
            $0.transport.lowercased() == profile.transport.lowercased() &&
            $0.security.lowercased() == profile.security.lowercased()
        })
    }
}
