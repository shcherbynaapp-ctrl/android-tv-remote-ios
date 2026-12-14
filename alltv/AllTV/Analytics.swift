import Foundation
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

/// Firebase starts only when GoogleService-Info.plist was added at build time.
enum AppAnalytics {
    private(set) static var isEnabled = false

    static func start() {
        #if canImport(FirebaseCore)
        guard !ScreenshotMode.isOn,
              Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
        isEnabled = true
        #endif
    }

    static func log(_ event: String, _ parameters: [String: Any]? = nil) {
        #if canImport(FirebaseAnalytics)
        guard isEnabled else { return }
        Analytics.logEvent(event, parameters: parameters)
        #endif
    }
}
