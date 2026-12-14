import Foundation

/// Sony Bravia IP control (models without Google TV / Android TV remote service):
/// IRCC over HTTP with a Pre-Shared Key set on the TV, volume through the audio JSON API.
final class SonyController: TVController {
    var onEvent: ((ControllerEvent) -> Void)?
    private let device: TVDevice
    private var codes: [String: String] = SonyController.defaults
    private var poll: Timer?
    private var pskKey: String { device.id + ".psk" }
    private var psk: String? { Keychain.get(pskKey) }

    init(device: TVDevice) { self.device = device }

    func connect() {
        guard psk != nil else {
            emit(.status(.needsCode(.psk, wrong: false)))
            return
        }
        emit(.status(.connecting))
        Task { [weak self] in
            guard let self else { return }
            guard let (data, code) = try? await self.rpc("system", "getPowerStatus") else {
                self.emit(.status(.failed(L("TV unreachable. Is it on and on the same Wi-Fi?"))))
                return
            }
            if code == 403 || code == 401 || (Net.json(data)?["error"] as? [Any])?.first as? Int == 403 {
                Keychain.delete(self.pskKey)
                self.emit(.status(.needsCode(.psk, wrong: true)))
                return
            }
            self.emit(.status(.connected))
            if let status = ((Net.json(data)?["result"] as? [Any])?.first as? [String: Any])?["status"] as? String {
                self.poweredOn = status == "active"
                self.emit(.power(self.poweredOn))
            }
            await self.loadCodes()
            await self.refreshVolume()
            await MainActor.run {
                self.poll?.invalidate()
                self.poll = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
                    Task { await self?.refreshVolume() }
                }
            }
        }
    }

    func submitCode(_ code: String) {
        Keychain.set(code, for: pskKey)
        connect()
    }

    private func rpc(_ service: String, _ method: String, params: [Any] = [], version: String = "1.0") async throws -> (Data, Int) {
        let body = Net.encode(["method": method, "id": 1, "params": params, "version": version])
        return try await Net.request("http://\(device.host)/sony/\(service)", method: "POST", body: body,
                                     headers: ["Content-Type": "application/json", "X-Auth-PSK": psk ?? ""])
    }

    private func loadCodes() async {
        guard let (data, _) = try? await rpc("system", "getRemoteControllerInfo"),
              let result = Net.json(data)?["result"] as? [Any], result.count > 1,
              let list = result[1] as? [[String: Any]] else { return }
        for item in list {
            if let name = item["name"] as? String, let value = item["value"] as? String { codes[name] = value }
        }
    }

    private func refreshVolume() async {
        guard let (data, _) = try? await rpc("audio", "getVolumeInformation"),
              let result = (Net.json(data)?["result"] as? [Any])?.first as? [[String: Any]],
              let speaker = result.first(where: { ($0["target"] as? String) == "speaker" }) ?? result.first,
              let level = speaker["volume"] as? Int else { return }
        emit(.volume(level: level, max: speaker["maxVolume"] as? Int ?? 100, muted: speaker["mute"] as? Bool ?? false))
    }

    func disconnect() {
        poll?.invalidate()
        poll = nil
    }

    private var poweredOn = true

    func send(_ key: RemoteKey) {
        if key == .power {
            poweredOn.toggle()
            let on = poweredOn
            Task { [weak self] in _ = try? await self?.rpc("system", "setPowerStatus", params: [["status": on]]) }
            emit(.power(on))
            return
        }
        guard let code = codes[Self.name(key)] else { return }
        let body = """
        <?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" \
        s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:X_SendIRCC \
        xmlns:u="urn:schemas-sony-com:service:IRCC:1"><IRCCCode>\(code)</IRCCCode></u:X_SendIRCC></s:Body></s:Envelope>
        """
        let host = device.host, psk = psk ?? ""
        Task { [weak self] in
            _ = try? await Net.request("http://\(host)/sony/IRCC", method: "POST", body: Data(body.utf8), headers: [
                "Content-Type": "text/xml; charset=UTF-8", "X-Auth-PSK": psk,
                "SOAPACTION": "\"urn:schemas-sony-com:service:IRCC:1#X_SendIRCC\""])
            if key.isVolume {
                try? await Task.sleep(nanoseconds: 300_000_000)
                await self?.refreshVolume()
            }
        }
    }

    func sendText(_ text: String) {
        Task { [weak self] in _ = try? await self?.rpc("appControl", "setTextForm", params: [text]) }
    }

    func launch(_ app: StreamingApp) {}

    private static func name(_ key: RemoteKey) -> String {
        switch key {
        case .power: return "PowerOff"
        case .input: return "Input"
        case .up: return "Up"
        case .down: return "Down"
        case .left: return "Left"
        case .right: return "Right"
        case .ok: return "Confirm"
        case .back: return "Return"
        case .exit: return "Exit"
        case .home: return "Home"
        case .menu: return "Options"
        case .info: return "Display"
        case .guide: return "GGuide"
        case .volumeUp: return "VolumeUp"
        case .volumeDown: return "VolumeDown"
        case .mute: return "Mute"
        case .channelUp: return "ChannelUp"
        case .channelDown: return "ChannelDown"
        case .playPause, .play: return "Play"
        case .pause: return "Pause"
        case .stop: return "Stop"
        case .rewind: return "Rewind"
        case .fastForward: return "Forward"
        case .previous: return "Prev"
        case .next: return "Next"
        case .digit(let n): return "Num\(n)"
        }
    }

    /// Standard Bravia IRCC codes, replaced by the TV's own list when it answers.
    private static let defaults: [String: String] = [
        "PowerOff": "AAAAAQAAAAEAAAAvAw==", "Input": "AAAAAQAAAAEAAAAlAw==",
        "Up": "AAAAAQAAAAEAAAB0Aw==", "Down": "AAAAAQAAAAEAAAB1Aw==", "Left": "AAAAAQAAAAEAAAA0Aw==",
        "Right": "AAAAAQAAAAEAAAAzAw==", "Confirm": "AAAAAQAAAAEAAABlAw==", "Return": "AAAAAgAAAJcAAAAjAw==",
        "Exit": "AAAAAQAAAAEAAABjAw==", "Home": "AAAAAQAAAAEAAABgAw==", "Options": "AAAAAgAAAJcAAAA2Aw==",
        "Display": "AAAAAQAAAAEAAAA6Aw==", "GGuide": "AAAAAQAAAKQAAABbAw==",
        "VolumeUp": "AAAAAQAAAAEAAAASAw==", "VolumeDown": "AAAAAQAAAAEAAAATAw==", "Mute": "AAAAAQAAAAEAAAAUAw==",
        "ChannelUp": "AAAAAQAAAAEAAAAQAw==", "ChannelDown": "AAAAAQAAAAEAAAARAw==",
        "Play": "AAAAAgAAAJcAAAAaAw==", "Pause": "AAAAAgAAAJcAAAAZAw==", "Stop": "AAAAAgAAAJcAAAAYAw==",
        "Rewind": "AAAAAgAAAJcAAAAbAw==", "Forward": "AAAAAgAAAJcAAAAcAw==",
        "Prev": "AAAAAgAAAJcAAAA8Aw==", "Next": "AAAAAgAAAJcAAAA9Aw==",
        "Num1": "AAAAAQAAAAEAAAAAAw==", "Num2": "AAAAAQAAAAEAAAABAw==", "Num3": "AAAAAQAAAAEAAAACAw==",
        "Num4": "AAAAAQAAAAEAAAADAw==", "Num5": "AAAAAQAAAAEAAAAEAw==", "Num6": "AAAAAQAAAAEAAAAFAw==",
        "Num7": "AAAAAQAAAAEAAAAGAw==", "Num8": "AAAAAQAAAAEAAAAHAw==", "Num9": "AAAAAQAAAAEAAAAIAw==",
        "Num0": "AAAAAQAAAAEAAAAJAw==",
    ]
}
