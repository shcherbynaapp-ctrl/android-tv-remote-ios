import Foundation

/// Google TV / Android TV (Xiaomi, Sony, Philips, TCL, Hisense, Sharp, Nokia, Chromecast, Shield ...)
/// over the Android TV Remote protocol v2: pairing on port 6467, control on 6466.
final class AndroidTVController: TVController {
    var onEvent: ((ControllerEvent) -> Void)?
    private let device: TVDevice
    private var session: RemoteSession?
    private var pairing: PairingSession?
    private var muted = false

    init(device: TVDevice) { self.device = device }

    func connect() {
        session?.stop()
        let s = RemoteSession(host: device.host)
        s.onStatus = { [weak self] status in
            guard let self else { return }
            switch status {
            case .connecting: self.emit(.status(.connecting))
            case .connected: self.emit(.status(.connected))
            case .needsPairing: self.startPairing()
            case .disconnected(let message): self.emit(.status(.failed(message)))
            }
        }
        s.onVolumeChange = { [weak self] level, max, muted in
            self?.muted = muted
            self?.emit(.volume(level: level, max: max, muted: muted))
        }
        s.onCurrentApp = { [weak self] app in self?.emit(.nowPlaying(AppNames.friendly(app))) }
        s.onPowerChange = { [weak self] on in self?.emit(.power(on)) }
        session = s
        s.start()
    }

    private func startPairing() {
        session?.stop()
        session = nil
        pairing?.cancel()
        let p = PairingSession(host: device.host, clientName: "TV Remote (iPhone)")
        p.onStatus = { [weak self] status in
            guard let self else { return }
            switch status {
            case .connecting, .verifying: self.emit(.status(.connecting))
            case .waitingForCode: self.emit(.status(.needsCode(.hex6, wrong: false)))
            case .wrongCode: self.emit(.status(.needsCode(.hex6, wrong: true)))
            case .paired:
                self.pairing = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.connect() }
            case .failed(let message): self.emit(.status(.failed(message)))
            }
        }
        pairing = p
        p.start()
    }

    func submitCode(_ code: String) { pairing?.submit(code: code.uppercased()) }

    func disconnect() {
        pairing?.cancel()
        session?.stop()
        pairing = nil
        session = nil
    }

    func send(_ key: RemoteKey) {
        guard let k = Self.code(key) else { return }
        session?.send(k)
    }

    func sendText(_ text: String) { session?.sendText(text) }
    func launch(_ app: StreamingApp) { session?.openLink(app.androidLink) }

    private static func code(_ key: RemoteKey) -> TVKey? {
        switch key {
        case .power: return .power
        case .input: return .tvInput
        case .up: return .dpadUp
        case .down: return .dpadDown
        case .left: return .dpadLeft
        case .right: return .dpadRight
        case .ok: return .dpadCenter
        case .back, .exit: return .back
        case .home: return .home
        case .menu: return .settings
        case .info: return .info
        case .guide: return .guide
        case .volumeUp: return .volumeUp
        case .volumeDown: return .volumeDown
        case .mute: return .mute
        case .channelUp: return .channelUp
        case .channelDown: return .channelDown
        case .playPause, .play, .pause: return .playPause
        case .stop: return .stop
        case .rewind: return .rewind
        case .fastForward: return .fastForward
        case .previous: return .previous
        case .next: return .next
        case .digit(let n): return TVKey(rawValue: 7 + n)
        }
    }
}
