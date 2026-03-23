import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class AppViewModel: ObservableObject {
    @Published var importURLText = ""
    @Published var importValidationMessage: String?
    @Published var profiles: [VLESSProfile] = []
    @Published var selectedProfileID: UUID? {
        didSet {
            if oldValue != selectedProfileID {
                persistState()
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
    @Published private(set) var systemProxyStatusLine = "Системный прокси: Выкл"
    @Published private(set) var diagnostics = ConnectionDiagnostics.empty
    @Published private(set) var isRefreshingDiagnostics = false
    @Published private(set) var xrayBinaryStatus = XrayBinaryStatus.unavailable
    @Published private(set) var profilePingByID: [UUID: Double] = [:]

    @Published private(set) var logs: [String] = []
    @Published var alertMessage: String?
    @Published var configErrorMessage: String?
    @Published var runtimeErrorMessage: String?
    @Published var profileEditorDraft = ProfileEditorDraft.empty
    @Published var isPresentingProfileEditor = false
    @Published private(set) var pendingDeleteProfile: VLESSProfile?

    private let profileStore: ProfileStoreService
    private let xrayService: XrayClientService
    private let systemProxyService: SystemProxyService
    private let diagnosticsService: ConnectionDiagnosticsService
    private let launchAtLoginService: LaunchAtLoginService
    private let profileTransferService: ProfileTransferService
    private let proxySessionStore: ProxySessionStoreService

    private let localSocksPort = AppConstants.Ports.socks
    private let localHTTPPort = AppConstants.Ports.http

    private var proxySnapshot: ProxySnapshot?
    private var systemProxyEnabledByApp = false
    private var diagnosticsTask: Task<Void, Never>?
    private var profilePingTask: Task<Void, Never>?

    init(
        profileStore: ProfileStoreService = ProfileStoreService(),
        xrayService: XrayClientService = XrayClientService(),
        systemProxyService: SystemProxyService = SystemProxyService(),
        diagnosticsService: ConnectionDiagnosticsService = ConnectionDiagnosticsService(),
        launchAtLoginService: LaunchAtLoginService = LaunchAtLoginService(),
        profileTransferService: ProfileTransferService = ProfileTransferService(),
        proxySessionStore: ProxySessionStoreService = ProxySessionStoreService()
    ) {
        self.profileStore = profileStore
        self.xrayService = xrayService
        self.systemProxyService = systemProxyService
        self.diagnosticsService = diagnosticsService
        self.launchAtLoginService = launchAtLoginService
        self.profileTransferService = profileTransferService
        self.proxySessionStore = proxySessionStore

        bindServiceCallbacks()
        recoverProxyStateIfNeeded()
        loadPersistedState()
        syncLaunchAtLoginState()
        refreshXrayBinaryStatus()
        refreshDiagnostics()
        refreshProfilePings()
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
            return "Нет"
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

    var hasProfiles: Bool {
        !profiles.isEmpty
    }

    func pingText(for profileID: UUID) -> String {
        guard let ping = profilePingByID[profileID] else {
            return "—"
        }
        return "\(Int(ping.rounded())) ms"
    }

    func importProfileFromText() {
        importValidationMessage = nil
        let input = importURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else {
            importValidationMessage = "Сначала вставь VLESS-ссылку."
            return
        }

        let links = extractProfileLinks(from: input)
        guard !links.isEmpty else {
            importValidationMessage = "VLESS-ссылки не найдены."
            return
        }

        var importedCount = 0
        var failures: [String] = []

        for link in links {
            do {
                let result = try createOrUpdateProfile(
                    from: link,
                    customName: nil,
                    editingProfileID: nil
                )
                appendLog("[system] Импортирован профиль '\(result.profile.name)'.")
                consumeProfileWarnings(result.warnings)
                importedCount += 1
            } catch {
                failures.append(error.localizedDescription)
                appendLog("[error] Import failed: \(error.localizedDescription)")
            }
        }

        if importedCount > 0 {
            importURLText = ""
        }

        if !failures.isEmpty {
            importValidationMessage = importedCount > 0
                ? "Импортировано \(importedCount), пропущено \(failures.count). Подробности смотри в логах."
                : failures[0]
        }
    }

    func importProfilesFromFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.plainText, .json]

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            let links = try profileTransferService.loadProfileLinks(from: data)
            importURLText = links.joined(separator: "\n")
            importProfileFromText()
        } catch {
            importValidationMessage = error.localizedDescription
            appendLog("[error] Не удалось импортировать файл: \(error.localizedDescription)")
        }
    }

    func pasteImportURLFromClipboard() {
        let pasteboard = NSPasteboard.general
        guard let text = pasteboard.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            alertMessage = "Буфер обмена пуст."
            return
        }

        importURLText = text
        importValidationMessage = nil
        appendLog("[system] VLESS-ссылка вставлена из буфера обмена.")
    }

    func presentCreateProfileEditor(prefilledURL: String? = nil) {
        profileEditorDraft = .create(url: prefilledURL ?? importURLText.trimmingCharacters(in: .whitespacesAndNewlines))
        isPresentingProfileEditor = true
    }

    func presentEditSelectedProfile() {
        guard let selectedProfile else {
            alertMessage = "Сначала выбери профиль."
            return
        }

        profileEditorDraft = .edit(profile: selectedProfile)
        isPresentingProfileEditor = true
    }

    func saveProfileEditor() {
        profileEditorDraft.validationMessage = nil

        let trimmedURL = profileEditorDraft.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = profileEditorDraft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let editingProfileID: UUID? = {
            if case .edit(let profileID) = profileEditorDraft.mode {
                return profileID
            }
            return nil
        }()

        do {
            let result = try createOrUpdateProfile(
                from: trimmedURL,
                customName: trimmedName.isEmpty ? nil : trimmedName,
                editingProfileID: editingProfileID
            )
            consumeProfileWarnings(result.warnings)
            isPresentingProfileEditor = false
            importURLText = ""
            appendLog("[system] Сохранен профиль '\(result.profile.name)'.")
        } catch {
            profileEditorDraft.validationMessage = error.localizedDescription
        }
    }

    func requestDeleteSelectedProfile() {
        guard let selectedProfile else { return }
        pendingDeleteProfile = selectedProfile
    }

    func exportSelectedProfile() {
        guard let selectedProfile else {
            alertMessage = "Сначала выбери профиль."
            return
        }

        do {
            let data = try profileTransferService.profileLinksData(for: [selectedProfile])
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.plainText]
            panel.nameFieldStringValue = "\(selectedProfile.name).txt"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .atomic)
            appendLog("[system] Экспортирован профиль '\(selectedProfile.name)'.")
        } catch {
            alertMessage = error.localizedDescription
            appendLog("[error] Не удалось экспортировать профиль: \(error.localizedDescription)")
        }
    }

    func exportBackup() {
        do {
            let data = try profileTransferService.backupData(for: profiles)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "TUANETBOX-Profiles.json"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .atomic)
            appendLog("[system] Экспортирована резервная копия: \(profiles.count) проф.")
        } catch {
            alertMessage = error.localizedDescription
            appendLog("[error] Не удалось экспортировать резервную копию: \(error.localizedDescription)")
        }
    }

    func restoreBackup() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            let restoredProfiles = try profileTransferService.loadBackup(from: data)
            var importedCount = 0
            var skippedCount = 0

            for profile in restoredProfiles {
                if isDuplicate(profile: profile) {
                    skippedCount += 1
                    continue
                }
                profiles.append(profile)
                importedCount += 1
            }

            profiles.sort(by: { $0.createdAt > $1.createdAt })
            if selectedProfileID == nil {
                selectedProfileID = profiles.first?.id
            }
            persistState()
            refreshDiagnostics()
            appendLog("[system] Восстановлено \(importedCount) профилей. Пропущено дублей: \(skippedCount).")
            refreshProfilePings()
        } catch {
            alertMessage = error.localizedDescription
            appendLog("[error] Не удалось восстановить резервную копию: \(error.localizedDescription)")
        }
    }

    func cancelPendingDeletion() {
        pendingDeleteProfile = nil
    }

    func confirmDeletePendingProfile() {
        guard let profile = pendingDeleteProfile else { return }
        pendingDeleteProfile = nil

        if connectedProfileID == profile.id {
            disconnect()
        }

        profiles.removeAll { $0.id == profile.id }
        if selectedProfileID == profile.id {
            selectedProfileID = profiles.first?.id
        }
        if lastUsedProfileID == profile.id {
            lastUsedProfileID = nil
        }

        appendLog("[system] Удален профиль '\(profile.name)'.")
        persistState()
        refreshDiagnostics()
        refreshProfilePings()
    }

    func connectSelectedProfile() {
        guard let profile = selectedProfile else {
            alertMessage = "Сначала выбери профиль."
            return
        }
        connect(profile)
    }

    func connectLastUsedProfile() {
        guard let lastUsedProfileID,
              let profile = profiles.first(where: { $0.id == lastUsedProfileID }) else {
            alertMessage = "Нет последнего использованного профиля."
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
        configErrorMessage = nil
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
        appendLog("[system] Логи скопированы в буфер обмена.")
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

    func refreshProfilePings() {
        let currentProfiles = profiles
        profilePingTask?.cancel()

        if currentProfiles.isEmpty {
            profilePingByID = [:]
            return
        }

        profilePingTask = Task.detached(priority: .utility) { [diagnosticsService] in
            var results: [UUID: Double] = [:]

            for profile in currentProfiles {
                if Task.isCancelled { return }
                if let ping = diagnosticsService.ping(host: profile.address) {
                    results[profile.id] = ping
                }
            }

            guard !Task.isCancelled else { return }
            let finalResults = results
            await MainActor.run {
                self.profilePingByID = finalResults
            }
        }
    }

    func refreshXrayBinaryStatus() {
        xrayBinaryStatus = xrayService.inspectXrayBinary()
    }

    func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(enabled)
            launchAtLoginEnabled = enabled
            persistState()
            appendLog("[system] Автозапуск \(enabled ? "включен" : "выключен").")
        } catch {
            launchAtLoginEnabled = launchAtLoginService.isEnabled()
            alertMessage = error.localizedDescription
            appendLog("[error] \(error.localizedDescription)")
        }
    }

    func prepareForApplicationTermination() {
        restoreSystemProxyIfNeeded(trigger: "app quit")
        xrayService.shutdownForApplicationTermination()
    }

    private func connect(_ profile: VLESSProfile) {
        guard canConnect else { return }
        configErrorMessage = nil
        runtimeErrorMessage = nil
        importValidationMessage = nil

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
                    try? proxySessionStore.save(snapshot: activation.snapshot)
                    systemProxyStatusLine = "Системный прокси: Вкл (\(activation.serviceName))"
                    appendLog("[system] Системный прокси включен для '\(activation.serviceName)'.")
                    refreshDiagnostics()
                } catch {
                    connectedProfileID = nil
                    systemProxyStatusLine = "Системный прокси: Ошибка"
                    appendLog("[error] Не удалось включить системный прокси: \(error.localizedDescription)")
                    runtimeErrorMessage = "Xray запустился, но системный прокси macOS включить не удалось."
                    alertMessage = "Xray запустился, но системный прокси включить не удалось. Подключение остановлено. Ошибка: \(error.localizedDescription)"
                    xrayService.disconnect()
                }
            } else {
                systemProxyStatusLine = "Системный прокси: Выкл (ручной режим)"
                appendLog("[system] Ручной режим: используй 127.0.0.1:\(localSocksPort) или 127.0.0.1:\(localHTTPPort).")
                refreshDiagnostics()
            }
        } catch {
            connectedProfileID = nil
            assignConnectionError(error)
            appendLog("[error] Ошибка подключения: \(error.localizedDescription)")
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
                configErrorMessage = nil
                runtimeErrorMessage = nil
                if connectedProfileID == nil {
                    connectedProfileID = selectedProfileID
                }
                refreshDiagnostics()
            case .disconnected:
                connectedProfileID = nil
                restoreSystemProxyIfNeeded(trigger: "xray stopped")
                if !systemProxyEnabledByApp && proxySnapshot == nil && proxyMode == .system {
                    systemProxyStatusLine = "Системный прокси: Выкл"
                }
                refreshDiagnostics()
            case .failed:
                connectedProfileID = nil
                runtimeErrorMessage = state.displayText
                restoreSystemProxyIfNeeded(trigger: "xray failure")
                if !systemProxyEnabledByApp && proxySnapshot == nil {
                    systemProxyStatusLine = "Системный прокси: Выкл"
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
            proxySessionStore.clear()
            appendLog("[system] Восстановлены предыдущие настройки системного прокси (\(trigger)).")
            systemProxyStatusLine = "Системный прокси: Восстановлен (\(proxySnapshot.serviceName))"
        } catch {
            proxySessionStore.clear()
            appendLog("[error] Не удалось восстановить предыдущие настройки системного прокси: \(error.localizedDescription)")
            alertMessage = "Не удалось восстановить предыдущие настройки системного прокси: \(error.localizedDescription)"
            systemProxyStatusLine = "Системный прокси: Ошибка восстановления"
        }

        systemProxyEnabledByApp = false
        self.proxySnapshot = nil
    }

    private func appendLog(_ line: String) {
        logs.append(LogTimestamp.line(line))
        if logs.count > AppConstants.maxLogLines {
            logs.removeFirst(logs.count - AppConstants.maxLogLines)
        }
    }

    private func loadPersistedState() {
        do {
            let state = try profileStore.loadState()
            profiles = state.profiles
            lastUsedProfileID = state.lastUsedProfileID
            proxyMode = state.proxyMode
            launchAtLoginEnabled = state.launchAtLoginEnabled
            selectedProfileID = state.selectedProfileID ?? state.lastUsedProfileID ?? state.profiles.first?.id
            appendLog("[system] Загружено сохраненных профилей: \(profiles.count).")
            refreshProfilePings()
        } catch {
            appendLog("[error] Не удалось загрузить сохраненные профили: \(error.localizedDescription)")
        }
    }

    private func persistState() {
        let state = PersistedAppState(
            profiles: profiles,
            lastUsedProfileID: lastUsedProfileID,
            selectedProfileID: selectedProfileID,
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

    private func recoverProxyStateIfNeeded() {
        guard let snapshot = (try? proxySessionStore.load()) ?? nil else {
            return
        }

        do {
            try systemProxyService.restore(from: snapshot)
            appendLog("[system] Восстановлено зависшее состояние системного прокси после прошлого запуска.")
        } catch {
            do {
                try systemProxyService.disableManagedProxy(serviceName: snapshot.serviceName)
                appendLog("[warning] Forced proxy cleanup for '\(snapshot.serviceName)' after failed restore.")
            } catch {
                appendLog("[error] Failed to clean stale system proxy state: \(error.localizedDescription)")
            }
        }

        proxySessionStore.clear()
        systemProxyEnabledByApp = false
        proxySnapshot = nil
        systemProxyStatusLine = "Системный прокси: Выкл"
    }

    private func applyProxyModeWhileConnected() {
        guard connectionState == .connected else {
            systemProxyStatusLine = proxyMode == .system ? "Системный прокси: Выкл" : "Системный прокси: Выкл (ручной режим)"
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
                try? proxySessionStore.save(snapshot: activation.snapshot)
                systemProxyStatusLine = "Системный прокси: Вкл (\(activation.serviceName))"
                appendLog("[system] Системный прокси включен для '\(activation.serviceName)' после смены режима.")
            } catch {
                systemProxyStatusLine = "Системный прокси: Ошибка"
                alertMessage = "Не удалось включить системный прокси после смены режима: \(error.localizedDescription)"
                appendLog("[error] Не удалось включить системный прокси после смены режима: \(error.localizedDescription)")
            }
        case .manual:
            restoreSystemProxyIfNeeded(trigger: "mode switch")
            systemProxyStatusLine = "Системный прокси: Выкл (ручной режим)"
            appendLog("[system] Ручной режим: используй 127.0.0.1:\(localSocksPort) или 127.0.0.1:\(localHTTPPort).")
        }

        refreshDiagnostics()
    }

    private func createOrUpdateProfile(
        from rawURL: String,
        customName: String?,
        editingProfileID: UUID?
    ) throws -> ParsedVLESSResult {
        let result = try xrayService.parseVLESSURL(rawURL, overrideName: customName)
        if isDuplicate(profile: result.profile, excluding: editingProfileID) {
            throw NSError(
                domain: AppConstants.productName,
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Похожий профиль уже существует."]
            )
        }

        let profile = makePersistedProfile(from: result.profile, editingProfileID: editingProfileID)
        if let existingIndex = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[existingIndex] = profile
        } else {
            profiles.insert(profile, at: 0)
        }

        selectedProfileID = profile.id
        persistState()
        refreshDiagnostics()
        refreshProfilePings()
        return ParsedVLESSResult(profile: profile, warnings: result.warnings)
    }

    private func makePersistedProfile(from parsedProfile: VLESSProfile, editingProfileID: UUID?) -> VLESSProfile {
        guard let editingProfileID,
              let existingProfile = profiles.first(where: { $0.id == editingProfileID }) else {
            return parsedProfile
        }

        var profile = parsedProfile
        profile.id = existingProfile.id
        profile.createdAt = existingProfile.createdAt
        if connectedProfileID == existingProfile.id {
            connectedProfileID = nil
            appendLog("[warning] Активный профиль '\(existingProfile.name)' изменен. Переподключись, чтобы применить новые настройки.")
            disconnect()
        }
        if lastUsedProfileID == existingProfile.id {
            lastUsedProfileID = existingProfile.id
        }
        return profile
    }

    private func consumeProfileWarnings(_ warnings: [String]) {
        for warning in warnings {
            appendLog("[warning] \(warning)")
        }
    }

    private func assignConnectionError(_ error: Error) {
        let message = error.localizedDescription

        if let serviceError = error as? VLESSServiceError {
            switch serviceError {
            case .configValidationFailed, .failedToWriteConfig:
                configErrorMessage = message
                runtimeErrorMessage = nil
            case .failedToStartXray, .xrayBinaryNotFound, .xrayAlreadyRunning, .failedToInspectXray:
                runtimeErrorMessage = message
            default:
                runtimeErrorMessage = message
            }
        } else {
            runtimeErrorMessage = message
        }

        refreshXrayBinaryStatus()
    }

    private func isDuplicate(profile: VLESSProfile, excluding excludedID: UUID? = nil) -> Bool {
        profiles.contains(where: {
            $0.id != excludedID &&
            $0.userID == profile.userID &&
            $0.address == profile.address &&
            $0.port == profile.port &&
            $0.transport.lowercased() == profile.transport.lowercased() &&
            $0.security.lowercased() == profile.security.lowercased()
        })
    }

    private func extractProfileLinks(from text: String) -> [String] {
        text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
