import Foundation
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

/// Thin wrapper around Firebase. Firebase is only started when
/// GoogleService-Info.plist is present in the app bundle (added at build time),
/// so the app still builds and runs without it.
enum AppAnalytics {
    private(set) static var isEnabled = false

    static func start() {
        #if canImport(FirebaseCore)
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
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
