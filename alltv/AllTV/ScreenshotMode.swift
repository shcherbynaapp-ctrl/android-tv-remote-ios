import Foundation

/// Debug-only: CI starts the app with `-screenshotScene <remote|brands|devices|keyboard|onboarding>`
/// to take App Store screenshots in the simulator, where there is no TV.
enum ScreenshotMode {
    static let scene: String? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "screenshotScene")
        #else
        return nil
        #endif
    }()

    static var isOn: Bool { scene != nil }

    static let devices: [TVDevice] = [
        TVDevice(name: "Living Room TV", model: "QE65Q80C", host: "192.168.1.24", platform: .samsung),
        TVDevice(name: "Bedroom LG OLED", model: "OLED55C3", host: "192.168.1.31", platform: .lg),
        TVDevice(name: "Xiaomi TV A Pro", model: "L55M8", host: "192.168.1.40", platform: .androidTV),
        TVDevice(name: "Kids Room TCL", model: "Roku TV", host: "192.168.1.52", platform: .roku),
    ]
}
