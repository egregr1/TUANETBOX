import SwiftUI

@main
struct VLESSApp: App {
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup("TUANETBOX") {
            MainView()
                .environmentObject(viewModel)
        }
        .defaultSize(width: 1240, height: 860)
        .windowResizability(.contentMinSize)

        MenuBarExtra(
            "TUANETBOX",
            systemImage: viewModel.connectionState == .connected
                ? "bolt.horizontal.circle.fill"
                : "bolt.horizontal.circle"
        ) {
            MenuBarContentView()
                .environmentObject(viewModel)
        }
    }
}
