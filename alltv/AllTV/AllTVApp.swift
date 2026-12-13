import SwiftUI

@main
struct AllTVApp: App {
    @StateObject private var remote = RemoteModel()

    init() {
        AppAnalytics.start()
        if UserDefaults.standard.bool(forKey: "keepAwake") { UIApplication.shared.isIdleTimerDisabled = true }
    }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(remote)
        }
    }
}
