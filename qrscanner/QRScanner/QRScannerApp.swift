import SwiftUI

@main
struct QRScannerApp: App {
    @StateObject private var store = HistoryStore()

    init() {
        AppAnalytics.start()
        ReviewPolicy.registerLaunch()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}
