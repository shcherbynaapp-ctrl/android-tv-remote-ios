import Foundation

/// Samsung Tizen Smart TVs (2016+): WebSocket remote channel on 8002 (TLS) or 8001,
/// volume read through UPnP RenderingControl on port 9197.
final class SamsungController: TVController {
    var onEvent: ((ControllerEvent) -> Void)?
    private let device: TVDevice
    private var socket: WebSocket?
    private var triedPlain = false
    private var connected = false
    private var approvalTimer: DispatchWorkItem?
    private var volumeTimer: Timer?
    private var tokenKey: String { device.id + ".token" }

    init(device: TVDevice) { self.device = device }

    func connect() {
        open(secure: !triedPlain)
    }

    private func open(secure: Bool) {
        socket?.close()
        connected = false
        emit(.status(.connecting))
        let name = Data("TV Remote".utf8).base64EncodedString()
        var url = secure ? "wss://\(device.host):8002" : "ws://\(device.host):8001"
        url += "/api/v2/channels/samsung.remote.control?name=\(name)"
        if secure, let token = Keychain.get(tokenKey) { url += "&token=\(token)" }
        guard let u = URL(string: url) else { return }
        let ws = WebSocket(url: u)
        ws.onText = { [weak self] text in self?.handle(text) }
        ws.onClose = { [weak self] error in
            guard let self else { return }
            self.approvalTimer?.cancel()
            if !self.connected && secure && !self.triedPlain {
                self.triedPlain = true
                self.open(secure: false)
            } else {
                self.connected = false
                self.emit(.status(.failed(L("TV unreachable. Is it on and on the same Wi-Fi?"))))
            }
        }
        socket = ws
        ws.open()
        let timer = DispatchWorkItem { [weak self] in
            guard let self, !self.connected else { return }
            self.emit(.status(.waitingForApproval))
        }
        approvalTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: timer)
    }

    private func handle(_ text: String) {
        guard let json = Net.json(Data(text.utf8)), let event = json["event"] as? String else { return }
        switch event {
        case "ms.channel.connect":
            approvalTimer?.cancel()
            if let token = (json["data"] as? [String: Any])?["token"] as? String { Keychain.set(token, for: tokenKey) }
            connected = true
            emit(.status(.connected))
            refreshVolume()
            volumeTimer?.invalidate()
            volumeTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in self?.refreshVolume() }
        case "ms.channel.unauthorized":
            approvalTimer?.cancel()
            emit(.status(.failed(L("The TV blocked this iPhone. On the TV open Settings → General → External Device Manager → Device Connection Manager and allow TV Remote."))))
        case "ms.channel.timeOut":
            emit(.status(.failed(L("The TV did not answer. Try again and press Allow on the TV."))))
        default:
            break
        }
    }

    func disconnect() {
        approvalTimer?.cancel()
        volumeTimer?.invalidate()
        socket?.onClose = nil
        socket?.close()
        socket = nil
    }

    private var playing = true

    func send(_ key: RemoteKey) {
        var code = Self.code(key)
        if key == .playPause {
            playing.toggle()
            code = playing ? "KEY_PLAY" : "KEY_PAUSE"
        }
        socket?.send(json: ["method": "ms.remote.control", "params": [
            "Cmd": "Click", "DataOfCmd": code, "Option": "false", "TypeOfRemote": "SendRemoteKey"]])
        if key.isVolume {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.refreshVolume() }
        }
    }

    func sendText(_ text: String) {
        socket?.send(json: ["method": "ms.remote.control", "params": [
            "Cmd": Data(text.utf8).base64EncodedString(), "DataOfCmd": "base64", "TypeOfRemote": "SendInputString"]])
        socket?.send(json: ["method": "ms.remote.control", "params": ["TypeOfRemote": "SendInputEnd"]])
    }

    func launch(_ app: StreamingApp) {
        let host = device.host
        Task { try? await Net.request("http://\(host):8001/api/v2/applications/\(app.samsungID)", method: "POST") }
    }

    func submitCode(_ code: String) {}

    // MARK: Volume over UPnP

    private func refreshVolume() {
        let host = device.host
        Task { [weak self] in
            guard let level = await Self.upnp(host, action: "GetVolume", field: "CurrentVolume") else { return }
            let mute = await Self.upnp(host, action: "GetMute", field: "CurrentMute")
            self?.emit(.volume(level: level, max: 100, muted: mute == 1))
        }
    }

    private static func upnp(_ host: String, action: String, field: String) async -> Int? {
        let body = """
        <?xml version="1.0" encoding="utf-8"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" \
        s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:\(action) \
        xmlns:u="urn:schemas-upnp-org:service:RenderingControl:1"><InstanceID>0</InstanceID>\
        <Channel>Master</Channel></u:\(action)></s:Body></s:Envelope>
        """
        guard let (data, code) = try? await Net.request(
            "http://\(host):9197/upnp/control/RenderingControl1", method: "POST", body: Data(body.utf8),
            headers: ["Content-Type": "text/xml; charset=\"utf-8\"",
                      "SOAPACTION": "\"urn:schemas-upnp-org:service:RenderingControl:1#\(action)\""]),
              code == 200 else { return nil }
        return Net.xml(String(decoding: data, as: UTF8.self), field).flatMap { Int($0) }
    }

    private static func code(_ key: RemoteKey) -> String {
        switch key {
        case .power: return "KEY_POWER"
        case .input: return "KEY_SOURCE"
        case .up: return "KEY_UP"
        case .down: return "KEY_DOWN"
        case .left: return "KEY_LEFT"
        case .right: return "KEY_RIGHT"
        case .ok: return "KEY_ENTER"
        case .back: return "KEY_RETURN"
        case .exit: return "KEY_EXIT"
        case .home: return "KEY_HOME"
        case .menu: return "KEY_MENU"
        case .info: return "KEY_INFO"
        case .guide: return "KEY_GUIDE"
        case .volumeUp: return "KEY_VOLUP"
        case .volumeDown: return "KEY_VOLDOWN"
        case .mute: return "KEY_MUTE"
        case .channelUp: return "KEY_CHUP"
        case .channelDown: return "KEY_CHDOWN"
        case .playPause, .play: return "KEY_PLAY"
        case .pause: return "KEY_PAUSE"
        case .stop: return "KEY_STOP"
        case .rewind: return "KEY_REWIND"
        case .fastForward: return "KEY_FF"
        case .previous: return "KEY_REWIND"
        case .next: return "KEY_FF"
        case .digit(let n): return "KEY_\(n)"
        }
    }
}
