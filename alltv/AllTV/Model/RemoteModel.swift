import SwiftUI
import UIKit

/// The state behind the remote screen and its display panel.
@MainActor
final class RemoteModel: ObservableObject {
    @Published private(set) var device: TVDevice?
    @Published private(set) var status: ConnectionStatus = .idle
    @Published private(set) var volume: Int?
    @Published private(set) var maxVolume = 100
    @Published private(set) var muted = false
    @Published private(set) var nowPlaying: String?
    @Published private(set) var powerOn = true
    /// Short text the display panel flashes after a key press.
    @Published private(set) var flash: Flash?
    /// For TVs that don't report their volume (Roku): +1 / −1 steps since connecting.
    @Published private(set) var volumeSteps = 0

    @AppStorage("haptics") var haptics = true

    struct Flash: Equatable {
        let id = UUID()
        let text: String
    }

    let store = DeviceStore()
    private var controller: TVController?
    private var flashClear: DispatchWorkItem?
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)

    var isConnected: Bool { status.isConnected }

    init() {
        if ScreenshotMode.isOn {
            device = TVDevice(name: "Living Room TV", model: "QE65Q80C", host: "192.168.1.24", platform: .samsung)
            status = .connected
            volume = 24
            nowPlaying = "Netflix"
        }
    }

    func setDemo() {
        device = TVDevice(name: L("Living Room TV"), model: "", host: "", platform: .androidTV)
        status = .connected
        volume = 18
        nowPlaying = "YouTube"
    }

    func demoVolume(_ v: Int) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { volume = v }
    }

    func reconnectLast() {
        guard !ScreenshotMode.isOn, controller == nil, let last = store.last else { return }
        connect(last)
    }

    func connect(_ device: TVDevice) {
        controller?.disconnect()
        self.device = device
        volume = nil
        volumeSteps = 0
        muted = false
        nowPlaying = nil
        status = .connecting
        let c = Controllers.make(for: device)
        c.onEvent = { [weak self] event in self?.handle(event) }
        controller = c
        c.connect()
        AppAnalytics.log("connect_start", ["platform": device.platform.rawValue])
    }

    func retry() {
        guard let device else { return }
        connect(device)
    }

    func disconnect() {
        controller?.disconnect()
        controller = nil
        status = .idle
    }

    func forget(_ d: TVDevice) {
        if d.id == device?.id { disconnect(); device = nil }
        store.forget(d)
    }

    private func handle(_ event: ControllerEvent) {
        switch event {
        case .status(let s):
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { status = s }
            if s == .connected, let device {
                store.remember(device)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                AppAnalytics.log("connect_ok", ["platform": device.platform.rawValue])
                Engagement.connected()
            }
            if case .failed = s { AppAnalytics.log("connect_fail", ["platform": device?.platform.rawValue ?? ""]) }
        case .volume(let level, let max, let m):
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                volume = level
                maxVolume = Swift.max(max, 1)
                muted = m
            }
        case .muted(let m):
            withAnimation { muted = m }
        case .nowPlaying(let app):
            withAnimation(.easeInOut) { nowPlaying = app }
        case .power(let on):
            withAnimation { powerOn = on }
        }
    }

    func press(_ key: RemoteKey) {
        if haptics { (key == .power ? rigid : light).impactOccurred() }
        showFlash(key.flash)
        Engagement.pressed()
        guard !ScreenshotMode.isOn else { return }
        guard let controller, isConnected else { return }
        controller.send(key)
        switch key {
        case .volumeUp:
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                volumeSteps += 1
                if let v = volume, device?.platform == .androidTV || device?.platform == .lg { volume = min(v + 1, maxVolume) }
                muted = false
            }
        case .volumeDown:
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                volumeSteps -= 1
                if let v = volume, device?.platform == .androidTV || device?.platform == .lg { volume = max(v - 1, 0) }
            }
        case .mute:
            if device?.platform == .roku || device?.platform == .vizio { withAnimation { muted.toggle() } }
        default:
            break
        }
    }

    func type(_ text: String) {
        controller?.sendText(text)
        showFlash("⌨︎")
    }

    func launch(_ app: StreamingApp) {
        if haptics { light.impactOccurred() }
        controller?.launch(app)
        showFlash(app.title)
        withAnimation { nowPlaying = app.title }
        AppAnalytics.log("launch_app", ["app": app.rawValue])
    }

    func submitCode(_ code: String) {
        status = .connecting
        controller?.submitCode(code)
    }

    private func showFlash(_ text: String) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { flash = Flash(text: text) }
        flashClear?.cancel()
        let clear = DispatchWorkItem { [weak self] in withAnimation(.easeOut(duration: 0.35)) { self?.flash = nil } }
        flashClear = clear
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: clear)
    }
}
