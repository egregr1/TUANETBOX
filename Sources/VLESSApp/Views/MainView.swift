import SwiftUI

struct MainView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var isShowingImportSheet = false
    @State private var isShowingSettingsSheet = false

    private let diagnosticsDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var body: some View {
        ZStack {
            MinimalBackdrop()

            VStack(spacing: 16) {
                headerSection
                heroSection
                profilesSection
                primaryActionSection
            }
            .padding(18)
            .frame(maxWidth: AppConstants.Window.maxWidth, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: AppConstants.Window.defaultWidth, height: AppConstants.Window.defaultHeight)
        .preferredColorScheme(.dark)
        .alert(AppConstants.productName, isPresented: alertBinding) {
            Button("ОК", role: .cancel) {}
        } message: {
            Text(viewModel.alertMessage ?? "")
        }
        .confirmationDialog(
            "Удалить профиль?",
            isPresented: deleteConfirmationBinding,
            presenting: viewModel.pendingDeleteProfile
        ) { profile in
            Button("Удалить \(profile.name)", role: .destructive) {
                viewModel.confirmDeletePendingProfile()
            }
            Button("Отмена", role: .cancel) {
                viewModel.cancelPendingDeletion()
            }
        } message: { profile in
            Text("Профиль '\(profile.name)' будет удален из локального хранилища.")
        }
        .sheet(isPresented: $isShowingImportSheet) {
            ImportProfilesSheet(
                importText: $viewModel.importURLText,
                validationMessage: viewModel.importValidationMessage,
                onPaste: { viewModel.pasteImportURLFromClipboard() },
                onImportLinks: { viewModel.importProfileFromText() },
                onImportFile: { viewModel.importProfilesFromFile() },
                onCreateManually: {
                    isShowingImportSheet = false
                    DispatchQueue.main.async {
                        viewModel.presentCreateProfileEditor(prefilledURL: viewModel.importURLText)
                    }
                }
            )
            .frame(minWidth: 420, idealWidth: 450, maxWidth: 480, minHeight: 420, idealHeight: 470, maxHeight: 560)
        }
        .sheet(isPresented: $isShowingSettingsSheet) {
            SettingsSheet(
                viewModel: viewModel,
                diagnosticsDateFormatter: diagnosticsDateFormatter,
                onClose: { isShowingSettingsSheet = false }
            )
            .frame(minWidth: 460, idealWidth: 500, maxWidth: 560, minHeight: 620, idealHeight: 700, maxHeight: 780)
        }
        .sheet(isPresented: profileEditorPresentedBinding) {
            ProfileEditorSheet(
                draft: $viewModel.profileEditorDraft,
                onPaste: { viewModel.pasteImportURLFromClipboard() },
                onSave: { viewModel.saveProfileEditor() },
                onCancel: { viewModel.isPresentingProfileEditor = false }
            )
            .frame(minWidth: 440, idealWidth: 480, maxWidth: 560, minHeight: 360, idealHeight: 420, maxHeight: 520)
        }
    }

    private var headerSection: some View {
        HStack(spacing: 12) {
            BrandLogoView(cornerRadius: 16)
                .frame(width: 52, height: 52)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(BrandTheme.stroke, lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(AppConstants.productName)
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(BrandTheme.ivory)

                Text("Простой клиент VLESS / Xray")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(BrandTheme.sand)
            }

            Spacer()

            IconButton(systemName: "plus") {
                isShowingImportSheet = true
            }

            IconButton(systemName: "gearshape") {
                viewModel.refreshXrayBinaryStatus()
                viewModel.refreshDiagnostics()
                viewModel.refreshProfilePings()
                isShowingSettingsSheet = true
            }
        }
    }

    private var heroSection: some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    statusBadge
                    Spacer()
                    SmallCapsuleLabel(text: viewModel.proxyModeStatusText)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(primaryProfileName)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(BrandTheme.ivory)
                        .lineLimit(2)

                    Text(primaryProfileSubtitle)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(BrandTheme.sand)
                        .lineLimit(2)
                }

                HStack(spacing: 10) {
                    MetricChip(title: "Пинг", value: primaryPingText)
                    MetricChip(title: "Профиль", value: viewModel.selectedProfile == nil ? "Нет" : "Выбран")
                }

                if let banner = primaryBanner {
                    InlineBanner(message: banner.message, tint: banner.tint)
                }
            }
        }
    }

    private var profilesSection: some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Профили")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(BrandTheme.ivory)
                    Spacer()
                    Text("\(viewModel.profiles.count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(BrandTheme.sand)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(BrandTheme.inkElevated)
                        )
                }

                if viewModel.profiles.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(BrandTheme.orange)

                        Text("Профилей пока нет")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(BrandTheme.ivory)

                        Text("Импортируй VLESS-ссылку, чтобы начать пользоваться приложением.")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(BrandTheme.sand)
                            .multilineTextAlignment(.center)

                        AppButton(title: "Добавить профиль", icon: "square.and.arrow.down", style: .primary, isEnabled: true) {
                            isShowingImportSheet = true
                        }
                    }
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 10) {
                            ForEach(viewModel.profiles) { profile in
                                CompactProfileCard(
                                    profile: profile,
                                    isSelected: viewModel.selectedProfileID == profile.id,
                                    isConnected: viewModel.connectedProfileID == profile.id,
                                    isLastUsed: viewModel.lastUsedProfileID == profile.id,
                                    pingText: viewModel.pingText(for: profile.id),
                                    maskedAddress: maskedEndpoint(for: profile),
                                    onSelect: { viewModel.selectProfile(profile.id) },
                                    onEdit: {
                                        viewModel.selectProfile(profile.id)
                                        viewModel.presentEditSelectedProfile()
                                    },
                                    onExport: {
                                        viewModel.selectProfile(profile.id)
                                        viewModel.exportSelectedProfile()
                                    },
                                    onDelete: {
                                        viewModel.selectProfile(profile.id)
                                        viewModel.requestDeleteSelectedProfile()
                                    }
                                )
                            }
                        }
                    }
                    .frame(maxHeight: 320)
                }
            }
        }
    }

    private var primaryActionSection: some View {
        VStack(spacing: 10) {
            AppButton(
                title: primaryButtonTitle,
                icon: primaryButtonIcon,
                style: primaryButtonStyle,
                isEnabled: primaryButtonEnabled
            ) {
                primaryAction()
            }

            HStack(spacing: 10) {
                secondaryTextButton(title: "Импорт") {
                    isShowingImportSheet = true
                }

                secondaryTextButton(title: "Настройки") {
                    isShowingSettingsSheet = true
                }
            }
        }
    }

    private var activeProfile: VLESSProfile? {
        if let connectedProfileID = viewModel.connectedProfileID,
           let connectedProfile = viewModel.profiles.first(where: { $0.id == connectedProfileID }) {
            return connectedProfile
        }
        return viewModel.selectedProfile
    }

    private var primaryProfileName: String {
        activeProfile?.name ?? "Готово к подключению"
    }

    private var primaryProfileSubtitle: String {
        guard let profile = activeProfile else {
            return "Добавь VLESS-профиль и подключись в одно нажатие."
        }

        return "\(maskedEndpoint(for: profile)) • \(profile.transport.uppercased())"
    }

    private var primaryPingText: String {
        guard let activeProfile else {
            return "—"
        }
        return viewModel.pingText(for: activeProfile.id)
    }

    private var primaryBanner: (message: String, tint: Color)? {
        if let runtimeErrorMessage = viewModel.runtimeErrorMessage {
            return (runtimeErrorMessage, BrandTheme.danger)
        }
        if let configErrorMessage = viewModel.configErrorMessage {
            return (configErrorMessage, BrandTheme.warning)
        }
        if let importValidationMessage = viewModel.importValidationMessage,
           viewModel.profiles.isEmpty {
            return (importValidationMessage, BrandTheme.warning)
        }
        if let xrayMessage = viewModel.xrayBinaryStatus.userMessage,
           !viewModel.xrayBinaryStatus.isAvailable {
            return (xrayMessage, BrandTheme.warning)
        }
        return nil
    }

    private var statusBadge: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            Text(viewModel.statusLine)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(BrandTheme.inkElevated)
        )
    }

    private var primaryButtonTitle: String {
        switch viewModel.connectionState {
        case .connecting:
            return "Подключение"
        case .connected:
            return "Отключить"
        case .disconnecting:
            return "Отключение"
        case .failed:
            return "Повторить"
        case .disconnected:
            return viewModel.hasProfiles ? "Подключить" : "Добавить профиль"
        }
    }

    private var primaryButtonIcon: String {
        switch viewModel.connectionState {
        case .connected, .disconnecting:
            return "power"
        case .connecting:
            return "bolt.horizontal.circle"
        default:
            return viewModel.hasProfiles ? "bolt.fill" : "plus"
        }
    }

    private var primaryButtonStyle: AppButton.Style {
        switch viewModel.connectionState {
        case .connected, .disconnecting:
            return .secondary
        default:
            return .primary
        }
    }

    private var primaryButtonEnabled: Bool {
        if !viewModel.hasProfiles {
            return true
        }
        if viewModel.connectionState == .connected || viewModel.connectionState == .disconnecting {
            return viewModel.canDisconnect
        }
        return viewModel.canConnect && viewModel.xrayBinaryStatus.isAvailable
    }

    private func primaryAction() {
        if !viewModel.hasProfiles {
            isShowingImportSheet = true
            return
        }

        if viewModel.connectionState == .connected || viewModel.connectionState == .disconnecting {
            viewModel.disconnect()
        } else {
            viewModel.connectSelectedProfile()
        }
    }

    private func maskedEndpoint(for profile: VLESSProfile) -> String {
        "\(maskedAddress(profile.address)):\(profile.port)"
    }

    private func maskedAddress(_ address: String) -> String {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let ipv4Parts = trimmed.split(separator: ".")
        if ipv4Parts.count == 4 {
            return "\(ipv4Parts[0]).•••.•••.\(ipv4Parts[3])"
        }

        let hostParts = trimmed.split(separator: ".")
        if hostParts.count >= 2 {
            return "•••.\(hostParts.suffix(2).joined(separator: "."))"
        }

        if trimmed.count > 6 {
            return "\(trimmed.prefix(3))•••"
        }

        return trimmed
    }

    private func secondaryTextButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(BrandTheme.sand)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.025))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.06), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var statusColor: Color {
        switch viewModel.connectionState {
        case .connected:
            return BrandTheme.success
        case .connecting, .disconnecting:
            return BrandTheme.orange
        case .failed:
            return BrandTheme.danger
        case .disconnected:
            return Color.white.opacity(0.55)
        }
    }

    private var alertBinding: Binding<Bool> {
        Binding(
            get: { viewModel.alertMessage != nil },
            set: { newValue in
                if !newValue {
                    viewModel.alertMessage = nil
                }
            }
        )
    }

    private var deleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { viewModel.pendingDeleteProfile != nil },
            set: { newValue in
                if !newValue {
                    viewModel.cancelPendingDeletion()
                }
            }
        )
    }

    private var profileEditorPresentedBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isPresentingProfileEditor },
            set: { viewModel.isPresentingProfileEditor = $0 }
        )
    }
}

private struct CompactProfileCard: View {
    let profile: VLESSProfile
    let isSelected: Bool
    let isConnected: Bool
    let isLastUsed: Bool
    let pingText: String
    let maskedAddress: String
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onExport: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(profile.name)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(BrandTheme.ivory)
                            .lineLimit(1)

                        if isConnected {
                            SmallCapsuleLabel(text: "Онлайн", tint: BrandTheme.success, foreground: Color.black)
                        } else if isLastUsed {
                            SmallCapsuleLabel(text: "Последний")
                        }

                        Spacer(minLength: 0)
                    }

                    Text(maskedAddress)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(BrandTheme.sand)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        MiniBadge(text: "VLESS")
                        MiniBadge(text: profile.transport.uppercased())
                        Spacer(minLength: 0)
                        Text(pingText)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(BrandTheme.sand)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(cardStroke, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Menu {
                Button("Редактировать", action: onEdit)
                Button("Экспортировать", action: onExport)
                Button("Удалить", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(BrandTheme.sand)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.03))
                    )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private var cardBackground: some ShapeStyle {
        isSelected ? AnyShapeStyle(BrandTheme.cardStrong) : AnyShapeStyle(BrandTheme.card)
    }

    private var cardStroke: Color {
        if isSelected {
            return BrandTheme.orange.opacity(0.8)
        }
        return Color.white.opacity(0.06)
    }
}

private struct ImportProfilesSheet: View {
    @Binding var importText: String
    let validationMessage: String?
    let onPaste: () -> Void
    let onImportLinks: () -> Void
    let onImportFile: () -> Void
    let onCreateManually: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            MinimalBackdrop()

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Добавление профиля")
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .foregroundStyle(BrandTheme.ivory)
                        Text("Вставь одну или несколько VLESS-ссылок, импортируй файл или создай профиль вручную.")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(BrandTheme.sand)
                    }
                    Spacer()
                    Button("Закрыть") { dismiss() }
                        .buttonStyle(.plain)
                        .foregroundStyle(BrandTheme.sand)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("VLESS-ссылки")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.6))

                    TextEditor(text: $importText)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .frame(minHeight: 170)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(BrandTheme.inkElevated)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                        )
                }

                if let validationMessage {
                    InlineBanner(message: validationMessage, tint: BrandTheme.warning)
                }

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        AppButton(title: "Вставить", icon: "doc.on.clipboard", style: .ghost, isEnabled: true, action: onPaste)
                        AppButton(title: "Импорт", icon: "square.and.arrow.down", style: .primary, isEnabled: true, action: onImportLinks)
                    }

                    HStack(spacing: 10) {
                        AppButton(title: "Импорт файла", icon: "tray.and.arrow.down", style: .secondary, isEnabled: true, action: onImportFile)
                        AppButton(title: "Вручную", icon: "square.and.pencil", style: .secondary, isEnabled: true, action: onCreateManually)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(22)
        }
        .preferredColorScheme(.dark)
    }
}

private struct SettingsSheet: View {
    @ObservedObject var viewModel: AppViewModel
    let diagnosticsDateFormatter: DateFormatter
    let onClose: () -> Void

    var body: some View {
        ZStack {
            MinimalBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Настройки")
                                .font(.system(size: 24, weight: .black, design: .rounded))
                                .foregroundStyle(BrandTheme.ivory)
                            Text("Технические параметры и диагностика вынесены сюда, отдельно от основного сценария подключения.")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(BrandTheme.sand)
                        }
                        Spacer()
                        Button("Закрыть", action: onClose)
                            .buttonStyle(.plain)
                            .foregroundStyle(BrandTheme.sand)
                    }

                    settingsPanel(title: "Общие") {
                        VStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Режим подключения")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.6))
                                Picker("Режим прокси", selection: proxyModeBinding) {
                                    ForEach(ProxyMode.allCases) { mode in
                                        Text(mode.displayName).tag(mode)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }

                            Toggle("Запускать при входе", isOn: launchAtLoginBinding)
                                .toggleStyle(.switch)
                                .tint(BrandTheme.orange)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(BrandTheme.ivory)
                        }
                    }

                    settingsPanel(title: "Профили") {
                        VStack(spacing: 10) {
                            AppButton(title: "Экспорт выбранного", icon: "square.and.arrow.up", style: .ghost, isEnabled: viewModel.selectedProfileID != nil) {
                                viewModel.exportSelectedProfile()
                            }
                            AppButton(title: "Резервная копия", icon: "externaldrive.badge.plus", style: .ghost, isEnabled: viewModel.hasProfiles) {
                                viewModel.exportBackup()
                            }
                            AppButton(title: "Восстановить копию", icon: "tray.and.arrow.down", style: .ghost, isEnabled: true) {
                                viewModel.restoreBackup()
                            }
                        }
                    }

                    settingsPanel(title: "Диагностика") {
                        VStack(spacing: 10) {
                            settingsRow("Сервер", valueOrUnavailable(viewModel.diagnostics.serverAddress))
                            settingsRow("IP сервера", valueOrUnavailable(viewModel.diagnostics.serverResolvedIP))
                            settingsRow("Пинг", viewModel.diagnostics.pingMilliseconds.map { "\(Int($0.rounded())) ms" } ?? "Недоступно")
                            settingsRow("Публичный IP", valueOrUnavailable(viewModel.diagnostics.publicIPAddress))
                            settingsRow("Proxy IP", valueOrUnavailable(viewModel.diagnostics.proxiedPublicIPAddress))
                            settingsRow("Обновлено", viewModel.diagnostics.updatedAt.map { diagnosticsDateFormatter.string(from: $0) } ?? "Никогда")

                            AppButton(title: "Обновить", icon: "arrow.clockwise", style: .ghost, isEnabled: !viewModel.isRefreshingDiagnostics) {
                                viewModel.refreshDiagnostics()
                                viewModel.refreshProfilePings()
                                viewModel.refreshXrayBinaryStatus()
                            }

                            if let errorMessage = viewModel.diagnostics.errorMessage {
                                InlineBanner(message: errorMessage, tint: BrandTheme.warning)
                            }
                        }
                    }

                    settingsPanel(title: "Xray") {
                        VStack(spacing: 10) {
                            settingsRow("Версия", viewModel.xrayBinaryStatus.displayVersion)
                            settingsRow("Путь", viewModel.xrayBinaryStatus.displayPath)
                            if let message = viewModel.xrayBinaryStatus.userMessage {
                                InlineBanner(message: message, tint: BrandTheme.warning)
                            }
                        }
                    }

                    settingsPanel(title: "Логи") {
                        VStack(spacing: 10) {
                            ScrollView(showsIndicators: false) {
                                LazyVStack(alignment: .leading, spacing: 6) {
                                    ForEach(Array(viewModel.logs.enumerated()), id: \.offset) { _, line in
                                        Text(line)
                                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                                            .foregroundStyle(logColor(for: line))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                            .frame(minHeight: 150, maxHeight: 230)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(BrandTheme.inkElevated)
                            )

                            HStack(spacing: 10) {
                                AppButton(title: "Копировать", icon: "document.on.document", style: .ghost, isEnabled: !viewModel.logs.isEmpty) {
                                    viewModel.copyLogsToClipboard()
                                }
                                AppButton(title: "Очистить", icon: "xmark", style: .secondary, isEnabled: !viewModel.logs.isEmpty) {
                                    viewModel.clearLogs()
                                }
                            }
                        }
                    }
                }
                .padding(22)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var proxyModeBinding: Binding<ProxyMode> {
        Binding(get: { viewModel.proxyMode }, set: { viewModel.proxyMode = $0 })
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(get: { viewModel.launchAtLoginEnabled }, set: { viewModel.updateLaunchAtLogin($0) })
    }

    private func settingsPanel<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
            content()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(BrandTheme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(BrandTheme.stroke, lineWidth: 1)
                )
        )
    }

    private func settingsRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.55))
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BrandTheme.inkElevated)
        )
    }

    private func valueOrUnavailable(_ value: String?) -> String {
        guard let value, !value.isEmpty else {
            return "Недоступно"
        }
        return value
    }

    private func logColor(for line: String) -> Color {
        if line.contains("[error]") || line.localizedCaseInsensitiveContains("failed") {
            return BrandTheme.danger
        }
        if line.contains("[warning]") || line.localizedCaseInsensitiveContains("warning") {
            return BrandTheme.orange
        }
        return BrandTheme.ivory.opacity(0.88)
    }
}

private struct SimplePanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack {
            content
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(BrandTheme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(BrandTheme.stroke, lineWidth: 1)
                )
        )
    }
}

private struct ProfileEditorSheet: View {
    @Binding var draft: ProfileEditorDraft
    let onPaste: () -> Void
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            MinimalBackdrop()

            VStack(alignment: .leading, spacing: 18) {
                Text(draft.mode.title)
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(BrandTheme.ivory)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Название профиля")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.6))

                    TextField("Название профиля", text: $draft.name)
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("VLESS URL")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.6))

                    TextEditor(text: $draft.url)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .frame(minHeight: 150)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(BrandTheme.inkElevated)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                        )
                }

                if let validationMessage = draft.validationMessage {
                    InlineBanner(message: validationMessage, tint: BrandTheme.warning)
                }

                Spacer()

                HStack(spacing: 10) {
                    AppButton(title: "Отмена", icon: "xmark", style: .ghost, isEnabled: true, action: onCancel)
                    AppButton(title: "Вставить", icon: "doc.on.clipboard", style: .secondary, isEnabled: true, action: onPaste)
                    AppButton(title: draft.mode.actionTitle, icon: "checkmark", style: .primary, isEnabled: true, action: onSave)
                }
            }
            .padding(22)
        }
        .preferredColorScheme(.dark)
    }
}

private struct MetricChip: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.45))
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BrandTheme.inkElevated)
        )
    }
}

private struct SmallCapsuleLabel: View {
    let text: String
    var tint: Color = Color.white.opacity(0.05)
    var foreground: Color = BrandTheme.sand

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(tint)
            )
    }
}

private struct MiniBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .black, design: .rounded))
            .foregroundStyle(BrandTheme.ivory)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
    }
}

private struct InlineBanner: View {
    let message: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)
            Text(message)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(tint.opacity(0.35), lineWidth: 1)
                )
        )
    }
}

private struct IconButton: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(BrandTheme.ivory)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(BrandTheme.inkElevated)
                )
        }
        .buttonStyle(.plain)
    }
}

struct AppButton: View {
    enum Style {
        case primary
        case secondary
        case ghost
    }

    let title: String
    let icon: String
    let style: Style
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .black))
                Text(title)
                    .font(.system(size: 13, weight: .black, design: .rounded))
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
    }

    private var foregroundColor: Color {
        switch style {
        case .primary:
            return Color.black
        case .secondary, .ghost:
            return BrandTheme.ivory
        }
    }

    private var background: AnyShapeStyle {
        switch style {
        case .primary:
            return AnyShapeStyle(BrandTheme.orange)
        case .secondary:
            return AnyShapeStyle(BrandTheme.inkElevated)
        case .ghost:
            return AnyShapeStyle(Color.white.opacity(0.025))
        }
    }

    private var borderColor: Color {
        switch style {
        case .primary:
            return BrandTheme.orange
        case .secondary:
            return Color.white.opacity(0.08)
        case .ghost:
            return Color.white.opacity(0.06)
        }
    }
}

private struct MinimalBackdrop: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            LinearGradient(
                colors: [Color.clear, BrandTheme.orangeSoft.opacity(0.12), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack {
                Rectangle()
                    .fill(BrandTheme.orange)
                    .frame(height: 2)
                    .opacity(0.9)
                Spacer()
            }
            .ignoresSafeArea()
        }
    }
}
