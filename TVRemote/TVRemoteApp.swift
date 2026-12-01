import SwiftUI

@main
struct TVRemoteApp: App {
    @StateObject private var model = AppModel()

    init() {
        AppAnalytics.start()
        ReviewPolicy.registerLaunch()
    }
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Neon.cyan)
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active: model.reconnectIfNeeded()
            case .background: model.disconnect()
            default: break
            }
        }
    }
}
