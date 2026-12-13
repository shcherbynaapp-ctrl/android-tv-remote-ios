import Foundation

/// LG webOS TVs: SSAP over WebSocket (wss 3001 on current firmware, ws 3000 on older),
/// navigation keys through the pointer input socket.
final class LGController: TVController {
    var onEvent: ((ControllerEvent) -> Void)?
    private let device: TVDevice
    private var socket: WebSocket?
    private var pointer: WebSocket?
    private var triedPlain = false
    private var registered = false
    private var muted = false
    private var nextID = 0
    private var keyName: String { device.id + ".clientkey" }

    init(device: TVDevice) { self.device = device }

    func connect() { open(secure: !triedPlain) }

    private func open(secure: Bool) {
        socket?.close()
        registered = false
        emit(.status(.connecting))
        guard let url = URL(string: secure ? "wss://\(device.host):3001" : "ws://\(device.host):3000") else { return }
        let ws = WebSocket(url: url)
        ws.onOpen = { [weak self] in self?.register() }
        ws.onText = { [weak self] text in self?.handle(text) }
        ws.onClose = { [weak self] _ in
            guard let self else { return }
            if !self.registered && secure && !self.triedPlain {
                self.triedPlain = true
                self.open(secure: false)
            } else {
                self.registered = false
                self.emit(.status(.failed(L("TV unreachable. Is it on and on the same Wi-Fi?"))))
            }
        }
        socket = ws
        ws.open()
    }

    private func register() {
        var payload = LGManifest.payload
        if let key = Keychain.get(keyName) { payload["client-key"] = key }
        socket?.send(json: ["type": "register", "id": "register_0", "payload": payload])
    }

    private func handle(_ text: String) {
        guard let msg = Net.json(Data(text.utf8)) else { return }
        let type = msg["type"] as? String ?? ""
        let id = msg["id"] as? String ?? ""
        let payload = msg["payload"] as? [String: Any] ?? [:]
        switch (type, id) {
        case ("response", "register_0"):
            if payload["pairingType"] as? String == "PROMPT" { emit(.status(.waitingForApproval)) }
        case ("registered", _):
            if let key = payload["client-key"] as? String { Keychain.set(key, for: keyName) }
            registered = true
            emit(.status(.connected))
            request("ssap://audio/getVolume", id: "vol", subscribe: true)
            request("ssap://com.webos.applicationManager/getForegroundAppInfo", id: "app", subscribe: true)
            request("ssap://com.webos.service.networkinput/getPointerInputSocket", id: "ptr")
        case ("error", "register_0"):
            Keychain.delete(keyName)
            emit(.status(.failed(L("The TV declined the connection. Try again and press Allow on the TV."))))
        case (_, "vol"):
            let status = payload["volumeStatus"] as? [String: Any] ?? payload
            if let level = status["volume"] as? Int {
                muted = (status["muteStatus"] as? Bool) ?? (status["muted"] as? Bool) ?? false
                emit(.volume(level: level, max: (status["maxVolume"] as? Int) ?? 100, muted: muted))
            }
        case (_, "app"):
            if let app = payload["appId"] as? String, !app.isEmpty { emit(.nowPlaying(AppNames.friendly(app))) }
        case (_, "ptr"):
            if let path = payload["socketPath"] as? String, let url = URL(string: path) { openPointer(url) }
        default:
            break
        }
    }

    private func openPointer(_ url: URL) {
        pointer?.close()
        let ws = WebSocket(url: url)
        ws.onClose = { [weak self] _ in self?.pointer = nil }
        pointer = ws
        ws.open()
    }

    private func request(_ uri: String, id: String? = nil, payload: [String: Any] = [:], subscribe: Bool = false) {
        nextID += 1
        var msg: [String: Any] = ["type": subscribe ? "subscribe" : "request", "id": id ?? "req_\(nextID)", "uri": uri]
        if !payload.isEmpty { msg["payload"] = payload }
        socket?.send(json: msg)
    }

    private func button(_ name: String) {
        if let pointer {
            pointer.send("type:button\nname:\(name)\n\n")
        } else {
            request("ssap://com.webos.service.networkinput/getPointerInputSocket", id: "ptr")
        }
    }

    func disconnect() {
        socket?.onClose = nil
        socket?.close()
        pointer?.close()
        socket = nil
        pointer = nil
    }

    func send(_ key: RemoteKey) {
        switch key {
        case .power: request("ssap://system/turnOff")
        case .volumeUp: request("ssap://audio/volumeUp")
        case .volumeDown: request("ssap://audio/volumeDown")
        case .mute: request("ssap://audio/setMute", payload: ["mute": !muted])
        case .channelUp: request("ssap://tv/channelUp")
        case .channelDown: request("ssap://tv/channelDown")
        case .play: request("ssap://media.controls/play")
        case .pause: request("ssap://media.controls/pause")
        case .playPause: button("PLAY")
        case .stop: request("ssap://media.controls/stop")
        case .rewind, .previous: request("ssap://media.controls/rewind")
        case .fastForward, .next: request("ssap://media.controls/fastForward")
        case .input: request("ssap://system.launcher/launch", payload: ["id": "com.webos.app.inputpicker"])
        case .up: button("UP")
        case .down: button("DOWN")
        case .left: button("LEFT")
        case .right: button("RIGHT")
        case .ok: button("ENTER")
        case .back: button("BACK")
        case .exit: button("EXIT")
        case .home: button("HOME")
        case .menu: button("MENU")
        case .info: button("INFO")
        case .guide: button("GUIDE")
        case .digit(let n): button("\(n)")
        }
    }

    func sendText(_ text: String) {
        request("ssap://com.webos.service.ime/insertText", payload: ["text": text, "replace": 0])
    }

    func launch(_ app: StreamingApp) {
        request("ssap://system.launcher/launch", payload: ["id": app.lgID])
    }

    func submitCode(_ code: String) {}
}

/// The public webOS remote app manifest (the same one used by open-source LG remote libraries).
enum LGManifest {
    static let signature = "eyJhbGdvcml0aG0iOiJSU0EtU0hBMjU2Iiwia2V5SWQiOiJ0ZXN0LXNpZ25pbmctY2VydCIsInNpZ25hdHVyZVZlcnNpb24iOjF9.hrVRgjCwXVvE2OOSpDZ58hR+59aFNwYDyjQgKk3auukd7pcegmE2CzPCa0bJ0ZsRAcKkCTJrWo5iDzNhMBWRyaMOv5zWSrthlf7G128qvIlpMT0YNY+n/FaOHE73uLrS/g7swl3/qH/BGFG2Hu4RlL48eb3lLKqTt2xKHdCs6Cd4RMfJPYnzgvI4BNrFUKsjkcu+WD4OO2A27Pq1n50cMchmcaXadJhGrOqH5YmHdOCj5NSHzJYrsW0HPlpuAx/ECMeIZYDh6RMqaFM2DXzdKX9NmmyqzJ3o/0lkk/N97gfVRLW5hA29yeAwaCViZNCP8iC9aO0q9fQojoa7NQnAtw=="

    static let payload: [String: Any] = [
        "forcePairing": false,
        "pairingType": "PROMPT",
        "manifest": [
            "appVersion": "1.1",
            "manifestVersion": 1,
            "permissions": [
                "LAUNCH", "LAUNCH_WEBAPP", "APP_TO_APP", "CLOSE", "TEST_OPEN", "TEST_PROTECTED", "CONTROL_AUDIO",
                "CONTROL_DISPLAY", "CONTROL_INPUT_JOYSTICK", "CONTROL_INPUT_MEDIA_RECORDING",
                "CONTROL_INPUT_MEDIA_PLAYBACK", "CONTROL_INPUT_TV", "CONTROL_POWER", "CONTROL_TV_SCREEN",
                "READ_APP_STATUS", "READ_CURRENT_CHANNEL", "READ_INPUT_DEVICE_LIST", "READ_NETWORK_STATE",
                "READ_RUNNING_APPS", "READ_TV_CHANNEL_LIST", "WRITE_NOTIFICATION_TOAST", "READ_POWER_STATE",
                "READ_COUNTRY_INFO", "CONTROL_INPUT_TEXT", "CONTROL_MOUSE_AND_KEYBOARD", "READ_INSTALLED_APPS",
                "READ_SETTINGS",
            ],
            "signatures": [["signature": signature, "signatureVersion": 1]],
            "signed": [
                "appId": "com.lge.test",
                "created": "20140509",
                "localizedAppNames": ["": "LG Remote App", "ko-KR": "리모컨 앱", "zxx-XX": "ЛГ Rэмotэ AПП"],
                "localizedVendorNames": ["": "LG Electronics"],
                "permissions": [
                    "TEST_SECURE", "CONTROL_INPUT_TEXT", "CONTROL_MOUSE_AND_KEYBOARD", "READ_INSTALLED_APPS",
                    "READ_LGE_SDX", "READ_NOTIFICATIONS", "SEARCH", "WRITE_SETTINGS", "WRITE_NOTIFICATION_ALERT",
                    "CONTROL_POWER", "READ_CURRENT_CHANNEL", "READ_RUNNING_APPS", "READ_UPDATE_INFO",
                    "UPDATE_FROM_REMOTE_APP", "READ_LGE_TV_INPUT_EVENTS", "READ_TV_CURRENT_TIME",
                ],
                "serial": "2f930e2d2cfe083771f68e4fe7bb07",
                "vendorId": "com.lge",
            ] as [String: Any],
        ] as [String: Any],
    ]
}
