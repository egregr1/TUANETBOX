import SwiftUI
import AppKit

@main
struct VLESSApp: App {
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup(AppConstants.productName) {
            MainView()
                .environmentObject(viewModel)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    viewModel.prepareForApplicationTermination()
                }
        }
        .defaultSize(width: AppConstants.Window.defaultWidth, height: AppConstants.Window.defaultHeight)
        .windowResizability(.contentSize)

        MenuBarExtra(
            AppConstants.productName,
            systemImage: viewModel.connectionState == .connected
                ? "bolt.horizontal.circle.fill"
                : "bolt.horizontal.circle"
        ) {
            MenuBarContentView()
                .environmentObject(viewModel)
        }
    }
}
