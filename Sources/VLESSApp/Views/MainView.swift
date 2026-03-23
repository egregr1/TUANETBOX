import SwiftUI

struct MainView: View {
    @EnvironmentObject private var viewModel: AppViewModel

    private let diagnosticsDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        ZStack {
            MinimalBackdrop()

            GeometryReader { proxy in
                let width = proxy.size.width
                let isNarrow = width < 1120
                let isCompact = width < 880
                let stackMetrics = width < 1420
                let sidebarWidth = min(max(width * 0.25, 240), 300)

                ScrollView(showsIndicators: true) {
                    VStack(spacing: 16) {
                        headerSection(compact: isCompact)

                        if isNarrow {
                            VStack(spacing: 16) {
                                profilesSection
                                importSection(compact: true)
                                metricsSection(stackVertically: true)
                                logsSection
                            }
                        } else {
                            HStack(alignment: .top, spacing: 16) {
                                profilesSection
                                    .frame(width: sidebarWidth)

                                VStack(spacing: 16) {
                                    importSection(compact: width < 1320)
                                    metricsSection(stackVertically: stackMetrics)
                                    logsSection
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: 1500, alignment: .leading)
                }
            }
        }
        .frame(minWidth: 700, minHeight: 560)
        .preferredColorScheme(.dark)
        .alert("TUANETBOX", isPresented: alertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.alertMessage ?? "")
        }
    }

    private func headerSection(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                BrandLogoView(cornerRadius: 22)
                    .frame(width: compact ? 72 : 84, height: compact ? 72 : 84)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 6) {
                    Text("TUANETBOX")
                        .font(.system(size: compact ? 28 : 34, weight: .black, design: .rounded))
                        .foregroundStyle(BrandTheme.ivory)

                    Text("Чистый локальный клиент для VLESS / Xray.")
                        .font(.system(size: compact ? 13 : 14, weight: .medium, design: .rounded))
                        .foregroundStyle(BrandTheme.sand)
                }

                Spacer(minLength: 0)
            }

            if compact {
                VStack(alignment: .leading, spacing: 8) {
                    infoPill("Status", value: viewModel.statusLine, tint: statusColor)
                    infoPill("Profile", value: viewModel.connectedProfileName, tint: BrandTheme.orange)
                    if let ping = viewModel.diagnostics.pingMilliseconds {
                        infoPill("Ping", value: "\(Int(ping.rounded())) ms", tint: BrandTheme.success)
                    }
                }
            } else {
                HStack(spacing: 10) {
                    infoPill("Status", value: viewModel.statusLine, tint: statusColor)
                    infoPill("Profile", value: viewModel.connectedProfileName, tint: BrandTheme.orange)
                    if let ping = viewModel.diagnostics.pingMilliseconds {
                        infoPill("Ping", value: "\(Int(ping.rounded())) ms", tint: BrandTheme.success)
                    }
                }
            }
        }
    }

    private var profilesSection: some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 18) {
                panelTitle("Profiles", subtitle: "\(viewModel.profiles.count) сохранено")

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(viewModel.profiles) { profile in
                            ProfileRow(
                                profile: profile,
                                isSelected: viewModel.selectedProfileID == profile.id,
                                isConnected: viewModel.connectedProfileID == profile.id
                            )
                            .onTapGesture {
                                viewModel.selectProfile(profile.id)
                            }
                        }
                    }
                }

                HStack(spacing: 10) {
                    AppButton(
                        title: "Удалить",
                        icon: "trash",
                        style: .secondary,
                        isEnabled: viewModel.selectedProfileID != nil
                    ) {
                        viewModel.removeSelectedProfile()
                    }

                    AppButton(
                        title: "Last",
                        icon: "clock.arrow.circlepath",
                        style: .ghost,
                        isEnabled: !viewModel.profiles.isEmpty
                    ) {
                        viewModel.connectLastUsedProfile()
                    }
                }
            }
        }
    }

    private func importSection(compact: Bool) -> some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 16) {
                panelTitle("Import", subtitle: "Добавь ссылку и сохрани профиль")

                if compact {
                    VStack(spacing: 10) {
                        importField

                        HStack(spacing: 10) {
                            pasteButton
                            addButton
                        }
                    }
                } else {
                    HStack(spacing: 10) {
                        importField
                        pasteButton.frame(width: 120)
                        addButton.frame(width: 120)
                    }
                }
            }
        }
    }

    private var importField: some View {
        TextField("vless://uuid@host:port?...#ProfileName", text: $viewModel.importURLText)
            .textFieldStyle(.plain)
            .font(.system(size: 14, weight: .medium, design: .monospaced))
            .foregroundStyle(BrandTheme.ivory)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(BrandTheme.inkElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
            )
    }

    private var pasteButton: some View {
        AppButton(
            title: "Paste",
            icon: "doc.on.clipboard",
            style: .ghost,
            isEnabled: true
        ) {
            viewModel.pasteImportURLFromClipboard()
        }
    }

    private var addButton: some View {
        AppButton(
            title: "Add",
            icon: "plus",
            style: .primary,
            isEnabled: true
        ) {
            viewModel.importProfileFromText()
        }
    }

    private func metricsSection(stackVertically: Bool) -> some View {
        Group {
            if stackVertically {
                VStack(spacing: 16) {
                    connectionSection
                    diagnosticsSection
                    portsSection
                }
            } else {
                HStack(alignment: .top, spacing: 16) {
                    connectionSection
                    diagnosticsSection
                    portsSection
                        .frame(width: 250)
                }
            }
        }
    }

    private var connectionSection: some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 16) {
                panelTitle("Connection", subtitle: "Управление Xray и системным proxy")

                VStack(spacing: 10) {
                    metricRow("Статус", viewModel.statusLine)
                    metricRow("Профиль", viewModel.connectedProfileName)
                    metricRow("Proxy", viewModel.systemProxyStatusLine.replacingOccurrences(of: "System proxy: ", with: ""))
                    metricRow("Режим", viewModel.proxyModeStatusText)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Режим подключения")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.6))

                    Picker("Proxy Mode", selection: proxyModeBinding) {
                        ForEach(ProxyMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Toggle("Запускать при входе в систему", isOn: launchAtLoginBinding)
                    .toggleStyle(.switch)
                    .tint(BrandTheme.orange)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(BrandTheme.ivory)

                HStack(spacing: 10) {
                    AppButton(
                        title: "Connect",
                        icon: "bolt.fill",
                        style: .primary,
                        isEnabled: viewModel.canConnect
                    ) {
                        viewModel.connectSelectedProfile()
                    }

                    AppButton(
                        title: "Disconnect",
                        icon: "power",
                        style: .secondary,
                        isEnabled: viewModel.canDisconnect
                    ) {
                        viewModel.disconnect()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var diagnosticsSection: some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    panelTitle("Diagnostics", subtitle: "Ping и IP-адреса подключения")
                    Spacer()

                    AppButton(
                        title: viewModel.isRefreshingDiagnostics ? "Refreshing" : "Refresh",
                        icon: "wave.3.right",
                        style: .ghost,
                        isEnabled: !viewModel.isRefreshingDiagnostics
                    ) {
                        viewModel.refreshDiagnostics()
                    }
                    .frame(width: 140)
                }

                VStack(spacing: 10) {
                    metricRow("Server", valueOrDash(viewModel.diagnostics.serverAddress))
                    metricRow("Resolved IP", valueOrDash(viewModel.diagnostics.serverResolvedIP))
                    metricRow("Ping", pingValue)
                    metricRow("Local IP", valueOrDash(viewModel.diagnostics.localIPAddress))
                    metricRow("Public IP", valueOrDash(viewModel.diagnostics.publicIPAddress))
                    metricRow("Proxy IP", proxyIPValue)
                    metricRow("Updated", updatedAtValue)
                }

                if let errorMessage = viewModel.diagnostics.errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(BrandTheme.warning)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var portsSection: some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 16) {
                panelTitle("Local Ports", subtitle: "Параметры локального запуска")

                VStack(spacing: 10) {
                    metricRow("SOCKS5", "127.0.0.1:10808")
                    metricRow("HTTP", "127.0.0.1:10809")
                    metricRow("Mode", viewModel.proxyModeStatusText)
                }
            }
        }
    }

    private var logsSection: some View {
        SimplePanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    panelTitle("Logs", subtitle: "stdout / stderr Xray")
                    Spacer()

                    HStack(spacing: 10) {
                        AppButton(
                            title: "Copy",
                            icon: "document.on.document",
                            style: .ghost,
                            isEnabled: !viewModel.logs.isEmpty
                        ) {
                            viewModel.copyLogsToClipboard()
                        }
                        .frame(width: 110)

                        AppButton(
                            title: "Clear",
                            icon: "xmark",
                            style: .secondary,
                            isEnabled: !viewModel.logs.isEmpty
                        ) {
                            viewModel.clearLogs()
                        }
                        .frame(width: 110)
                    }
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(viewModel.logs.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(logColor(for: line))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color.white.opacity(0.03))
                                )
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(BrandTheme.inkElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(0.06), lineWidth: 1)
                        )
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func panelTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)

            Text(subtitle)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(BrandTheme.sand)
        }
    }

    private func metricRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.58))

            Spacer()

            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BrandTheme.inkElevated)
        )
    }

    private func infoPill(_ title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)

            Text("\(title): \(value)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(BrandTheme.inkElevated)
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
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

    private var pingValue: String {
        guard let ping = viewModel.diagnostics.pingMilliseconds else {
            return "Unavailable"
        }
        return "\(Int(ping.rounded())) ms"
    }

    private var proxyIPValue: String {
        if viewModel.connectionState != .connected {
            return "Connect first"
        }
        return valueOrDash(viewModel.diagnostics.proxiedPublicIPAddress)
    }

    private var updatedAtValue: String {
        guard let date = viewModel.diagnostics.updatedAt else {
            return "Never"
        }
        return diagnosticsDateFormatter.string(from: date)
    }

    private func valueOrDash(_ value: String?) -> String {
        guard let value, !value.isEmpty else {
            return "Unavailable"
        }
        return value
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

    private var proxyModeBinding: Binding<ProxyMode> {
        Binding(
            get: { viewModel.proxyMode },
            set: { viewModel.proxyMode = $0 }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { viewModel.launchAtLoginEnabled },
            set: { viewModel.updateLaunchAtLogin($0) }
        )
    }
}

private struct SimplePanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack {
            content
        }
        .padding(20)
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

private struct ProfileRow: View {
    let profile: VLESSProfile
    let isSelected: Bool
    let isConnected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(profile.name)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(BrandTheme.ivory)
                    .lineLimit(1)

                Spacer()

                if isConnected {
                    Circle()
                        .fill(BrandTheme.success)
                        .frame(width: 9, height: 9)
                }
            }

            Text("\(profile.address):\(profile.port)")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(BrandTheme.sand)

            HStack(spacing: 8) {
                profileTag(profile.transport.uppercased())
                profileTag(profile.security.uppercased())
                if let flow = profile.flow, !flow.isEmpty {
                    profileTag(flow.uppercased())
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isSelected ? BrandTheme.orangeSoft.opacity(0.22) : BrandTheme.inkElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(isSelected ? BrandTheme.orange.opacity(0.8) : Color.white.opacity(0.05), lineWidth: 1)
                )
        )
    }

    private func profileTag(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .black, design: .rounded))
            .foregroundStyle(BrandTheme.ivory.opacity(0.82))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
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
                colors: [Color.clear, BrandTheme.orangeSoft.opacity(0.15), Color.clear],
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
