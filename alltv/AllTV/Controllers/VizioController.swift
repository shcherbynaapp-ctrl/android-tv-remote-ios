import Foundation

/// Vizio SmartCast TVs: HTTPS API on port 7345 (9000 on older firmware), PIN pairing.
final class VizioController: TVController {
    var onEvent: ((ControllerEvent) -> Void)?
    private let device: TVDevice
    private var port = 7345
    private var pairingToken: Int?
    private var poll: Timer?
    private var tokenKey: String { device.id + ".auth" }
    private var base: String { "https://\(device.host):\(port)" }
    private static let deviceID: String = {
        if let id = UserDefaults.standard.string(forKey: "vizioDeviceID") { return id }
        let id = "tvremote-" + UUID().uuidString.prefix(8).lowercased()
        UserDefaults.standard.set(id, forKey: "vizioDeviceID")
        return id
    }()

    init(device: TVDevice) { self.device = device }

    private var headers: [String: String] {
        var h = ["Content-Type": "application/json"]
        if let t = Keychain.get(tokenKey) { h["AUTH"] = t }
        return h
    }

    func connect() {
        emit(.status(.connecting))
        Task { [weak self] in
            guard let self else { return }
            var reply = try? await Net.request(self.base + "/state/device/power_mode", headers: self.headers)
            if reply == nil {
                self.port = 9000
                reply = try? await Net.request(self.base + "/state/device/power_mode", headers: self.headers)
            }
            guard let (data, _) = reply else {
                self.emit(.status(.failed(L("TV unreachable. Is it on and on the same Wi-Fi?"))))
                return
            }
            let result = ((Net.json(data)?["STATUS"] as? [String: Any])?["RESULT"] as? String ?? "").uppercased()
            if Keychain.get(self.tokenKey) == nil || result == "URI_NOT_FOUND" || result == "BLOCKED" {
                await self.startPairing()
                return
            }
            self.emit(.status(.connected))
            await self.refreshVolume()
            await MainActor.run {
                self.poll?.invalidate()
                self.poll = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
                    Task { await self?.refreshVolume() }
                }
            }
        }
    }

    private func startPairing() async {
        let body = Net.encode(["DEVICE_ID": Self.deviceID, "DEVICE_NAME": "TV Remote (iPhone)"])
        guard let (data, _) = try? await Net.request(base + "/pairing/start", method: "PUT", body: body,
                                                     headers: ["Content-Type": "application/json"]),
              let item = Net.json(data)?["ITEM"] as? [String: Any], let token = item["PAIRING_REQ_TOKEN"] as? Int else {
            emit(.status(.failed(L("The TV did not start pairing. Turn it on and try again."))))
            return
        }
        pairingToken = token
        emit(.status(.needsCode(.pin4, wrong: false)))
    }

    func submitCode(_ code: String) {
        guard let token = pairingToken else { return }
        emit(.status(.connecting))
        let body = Net.encode(["DEVICE_ID": Self.deviceID, "CHALLENGE_TYPE": 1, "RESPONSE_VALUE": code,
                               "PAIRING_REQ_TOKEN": token])
        Task { [weak self] in
            guard let self else { return }
            guard let (data, _) = try? await Net.request(self.base + "/pairing/pair", method: "PUT", body: body,
                                                         headers: ["Content-Type": "application/json"]),
                  let auth = (Net.json(data)?["ITEM"] as? [String: Any])?["AUTH_TOKEN"] as? String else {
                self.emit(.status(.needsCode(.pin4, wrong: true)))
                return
            }
            Keychain.set(auth, for: self.tokenKey)
            self.connect()
        }
    }

    private func refreshVolume() async {
        guard let (data, _) = try? await Net.request(base + "/menu_native/dynamic/tv_settings/audio/volume", headers: headers),
              let item = (Net.json(data)?["ITEMS"] as? [[String: Any]])?.first,
              let level = item["VALUE"] as? Int else { return }
        emit(.volume(level: level, max: 100, muted: false))
    }

    func disconnect() {
        poll?.invalidate()
        poll = nil
    }

    func send(_ key: RemoteKey) {
        if case .digit = key { return }
        let (set, code) = Self.code(key)
        let body = Net.encode(["KEYLIST": [["CODESET": set, "CODE": code, "ACTION": "KEYPRESS"]]])
        let url = base + "/key_command/", headers = headers
        Task { [weak self] in
            _ = try? await Net.request(url, method: "PUT", body: body, headers: headers)
            if key.isVolume { await self?.refreshVolume() }
        }
    }

    func sendText(_ text: String) {}
    func launch(_ app: StreamingApp) {}

    private static func code(_ key: RemoteKey) -> (Int, Int) {
        switch key {
        case .power: return (11, 2)
        case .input: return (7, 1)
        case .down: return (3, 0)
        case .left: return (3, 1)
        case .ok: return (3, 2)
        case .up: return (3, 8)
        case .right: return (3, 7)
        case .back: return (4, 0)
        case .home: return (4, 15)
        case .menu: return (4, 8)
        case .info, .guide: return (4, 6)
        case .exit: return (9, 0)
        case .volumeDown: return (5, 0)
        case .volumeUp: return (5, 1)
        case .mute: return (5, 4)
        case .channelDown: return (8, 0)
        case .channelUp: return (8, 1)
        case .play, .playPause: return (2, 3)
        case .pause, .stop: return (2, 2)
        case .rewind, .previous: return (2, 1)
        case .fastForward, .next: return (2, 0)
        case .digit: return (0, 0)
        }
    }
}
