import Foundation

/// Roku TVs and players (TCL, Hisense, Sharp Roku TV ...): External Control Protocol on port 8060.
final class RokuController: TVController {
    var onEvent: ((ControllerEvent) -> Void)?
    private let device: TVDevice
    private var poll: Timer?
    private var base: String { "http://\(device.host):8060" }

    init(device: TVDevice) { self.device = device }

    func connect() {
        emit(.status(.connecting))
        let base = base
        Task { [weak self] in
            guard let (data, code) = try? await Net.request(base + "/query/device-info"), code == 200 else {
                self?.emit(.status(.failed(L("TV unreachable. Is it on and on the same Wi-Fi?"))))
                return
            }
            let xml = String(decoding: data, as: UTF8.self)
            self?.emit(.status(.connected))
            if let mode = Net.xml(xml, "power-mode") { self?.emit(.power(mode == "PowerOn")) }
            await self?.refreshApp()
            await MainActor.run {
                self?.poll?.invalidate()
                self?.poll = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { _ in
                    Task { await self?.refreshApp() }
                }
            }
        }
    }

    private func refreshApp() async {
        guard let (data, _) = try? await Net.request(base + "/query/active-app") else { return }
        if let app = Net.xml(String(decoding: data, as: UTF8.self), "app")?
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression), !app.isEmpty {
            emit(.nowPlaying(app == "Roku" ? L("Home") : app))
        }
    }

    func disconnect() {
        poll?.invalidate()
        poll = nil
    }

    func send(_ key: RemoteKey) { press(Self.code(key)) }

    private func press(_ code: String) {
        let url = base + "/keypress/" + code
        Task { try? await Net.request(url, method: "POST") }
    }

    func sendText(_ text: String) {
        let base = base
        Task {
            for ch in text {
                let lit = String(ch).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                _ = try? await Net.request(base + "/keypress/Lit_" + lit, method: "POST")
            }
        }
    }

    func launch(_ app: StreamingApp) {
        let url = base + "/launch/" + app.rokuID
        Task { try? await Net.request(url, method: "POST") }
    }

    func submitCode(_ code: String) {}

    private static func code(_ key: RemoteKey) -> String {
        switch key {
        case .power: return "Power"
        case .input: return "InputHDMI1"
        case .up: return "Up"
        case .down: return "Down"
        case .left: return "Left"
        case .right: return "Right"
        case .ok: return "Select"
        case .back, .exit: return "Back"
        case .home: return "Home"
        case .menu, .info: return "Info"
        case .guide: return "Search"
        case .volumeUp: return "VolumeUp"
        case .volumeDown: return "VolumeDown"
        case .mute: return "VolumeMute"
        case .channelUp: return "ChannelUp"
        case .channelDown: return "ChannelDown"
        case .playPause, .play, .pause, .stop: return "Play"
        case .rewind, .previous: return "Rev"
        case .fastForward, .next: return "Fwd"
        case .digit(let n): return "Lit_\(n)"
        }
    }
}
