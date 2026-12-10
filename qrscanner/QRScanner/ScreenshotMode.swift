import Foundation

/// Debug-only: CI starts the app with `-screenshotScene <scanner|result|history|wifi|product>`
/// to take App Store screenshots in the simulator, where there is no camera.
enum ScreenshotMode {
    static let scene: String? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "screenshotScene")
        #else
        return nil
        #endif
    }()

    static var isOn: Bool { scene != nil }

    static let samples: [ScanItem] = [
        ScanItem(payload: "https://www.apple.com/iphone/", symbology: "QR", minutesAgo: 2),
        ScanItem(payload: "WIFI:T:WPA;S:Home Wi-Fi 5G;P:sunny-day-2026;;", symbology: "QR", minutesAgo: 40, favorite: true),
        ScanItem(payload: "4006381333931", symbology: "EAN13", minutesAgo: 95),
        ScanItem(payload: "mailto:hello@example.com", symbology: "QR", minutesAgo: 60 * 5),
        ScanItem(payload: "tel:+380441234567", symbology: "QR", minutesAgo: 60 * 26),
        ScanItem(payload: "https://maps.apple.com/?ll=50.4501,30.5234", symbology: "QR", minutesAgo: 60 * 50, favorite: true),
        ScanItem(payload: "TICKET-7F3A-22B9", symbology: "Code128", minutesAgo: 60 * 72),
    ]
}
