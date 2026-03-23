import SwiftUI

struct MenuBarContentView: View {
    @EnvironmentObject private var viewModel: AppViewModel

    var body: some View {
        ZStack {
            Color.black

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    BrandLogoView(cornerRadius: 16)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(BrandTheme.stroke, lineWidth: 1)
                        )
                    .frame(width: 52, height: 52)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("TUANETBOX")
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(BrandTheme.ivory)

                        Text(viewModel.statusLine)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(BrandTheme.sand)
                    }
                }

                menuMetric("Профиль", viewModel.connectedProfileName)
                menuMetric("Прокси", viewModel.systemProxyStatusLine.replacingOccurrences(of: "Системный прокси: ", with: ""))
                menuMetric("Пинг", viewModel.diagnostics.pingMilliseconds.map { "\(Int($0.rounded())) ms" } ?? "Недоступно")
                menuMetric("Режим", viewModel.proxyModeStatusText)
                menuMetric("Xray", viewModel.xrayBinaryStatus.displayVersion)

                if let xrayMessage = viewModel.xrayBinaryStatus.userMessage {
                    Text(xrayMessage)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(BrandTheme.orange)
                }

                if !viewModel.profiles.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Профили")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.5))

                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(viewModel.profiles) { profile in
                                    Button {
                                        if viewModel.connectionState == .connected {
                                            viewModel.selectProfile(profile.id)
                                        } else {
                                            viewModel.connectProfile(profile.id)
                                        }
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: profile.id == viewModel.connectedProfileID ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(profile.id == viewModel.connectedProfileID ? BrandTheme.success : Color.white.opacity(0.3))

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(profile.name)
                                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                                    .foregroundStyle(BrandTheme.ivory)
                                                    .lineLimit(1)
                                                Text("\(profile.address):\(profile.port)")
                                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                                    .foregroundStyle(BrandTheme.sand)
                                                    .lineLimit(1)
                                            }

                                            Spacer()
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(profile.id == viewModel.selectedProfileID ? Color.white.opacity(0.06) : BrandTheme.inkElevated)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .frame(maxHeight: 150)
                    }
                }

                HStack(spacing: 10) {
                    AppButton(
                        title: "Подключить",
                        icon: "bolt.fill",
                        style: .primary,
                        isEnabled: !viewModel.profiles.isEmpty && viewModel.canConnect && viewModel.xrayBinaryStatus.isAvailable
                    ) {
                        viewModel.connectLastUsedProfile()
                    }

                    AppButton(
                        title: "Стоп",
                        icon: "power",
                        style: .secondary,
                        isEnabled: viewModel.canDisconnect
                    ) {
                        viewModel.disconnect()
                    }
                }

                AppButton(
                    title: "Открыть окно",
                    icon: "macwindow",
                    style: .ghost,
                    isEnabled: true
                ) {
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            .padding(16)
        }
        .frame(width: 320)
    }

    private func menuMetric(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.5))

            Spacer()

            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(BrandTheme.ivory)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BrandTheme.inkElevated)
        )
    }
}
