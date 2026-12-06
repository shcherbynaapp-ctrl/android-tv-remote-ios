import Foundation

/// Debug-only mode used by CI to take App Store screenshots in the simulator
/// without a real TV. Started with the launch argument `-screenshotScene <scene>`
/// where scene is remote, touchpad, more, devices, pairing, settings, review or offline.
/// Release builds never enable it.
enum ScreenshotMode {
    static let scene: String? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "screenshotScene")
        #else
        return nil
        #endif
    }()

    static var isOn: Bool { scene != nil }
}
