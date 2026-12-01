import Foundation
import Network

/// Android TV key codes used by the app.
enum TVKey: Int {
    case home = 3, back = 4
    case num0 = 7, num1, num2, num3, num4, num5, num6, num7, num8, num9
    case dpadUp = 19, dpadDown = 20, dpadLeft = 21, dpadRight = 22, dpadCenter = 23
    case volumeUp = 24, volumeDown = 25, power = 26
    case enter = 66, delete = 67
    case menu = 82, search = 84
    case playPause = 85, stop = 86, next = 87, previous = 88, rewind = 89, fastForward = 90
    case mute = 164, info = 165
    case channelUp = 166, channelDown = 167
    case guide = 172, settings = 176, tvInput = 178
    case captions = 175, assistant = 219, sleep = 223
}

enum KeyDirection: Int {
    case startLong = 1, endLong = 2, short = 3
}

/// Control connection over port 6466 after pairing.
final class RemoteSession {
    enum Status: Equatable {
        case connecting
        case connected
        case needsPairing
        case disconnected(String)
    }

    var onStatus: ((Status) -> Void)?
    var onPowerChange: ((Bool) -> Void)?
    var onVolumeChange: ((_ level: Int, _ max: Int, _ muted: Bool) -> Void)?
    var onCurrentApp: ((String) -> Void)?

    private let host: String
    private var connection: TLSConnection?
    private var configured = false
    private var stopped = false
    private var imeCounter = 0
    private var fieldCounter = 0

    // RemoteMessage field numbers
    private enum F {
        static let configure = 1, setActive = 2, error = 3
        static let pingRequest = 8, pingResponse = 9
        static let keyInject = 10, imeKeyInject = 20, imeBatchEdit = 21, imeShowRequest = 22
        static let start = 40, setVolumeLevel = 50
        static let appLinkLaunch = 90
    }
    /// Feature bits: ping | key | ime | power | volume | app link
    private static let features = 622

    init(host: String) { self.host = host }

    func start() {
        guard let id = ClientIdentity.shared else {
            onStatus?(.disconnected(L("Не найден сертификат приложения")))
            return
        }
        stopped = false
        configured = false
        onStatus?(.connecting)
        let conn = TLSConnection(host: host, port: 6466, identity: id.identity)
        conn.onEvent = { [weak self] event in
            guard let self, !self.stopped else { return }
            switch event {
            case .ready:
                break // wait for the TV's RemoteConfigure
            case .failed(let error):
                self.handleDrop(error)
            case .closed:
                self.handleDrop(nil)
            }
        }
        conn.onMessage = { [weak self] data in self?.handle(data) }
        connection = conn
        conn.start()
    }

    func stop() {
        stopped = true
        connection?.onEvent = nil
        connection?.cancel()
        connection = nil
    }

    // MARK: Commands

    func send(_ key: TVKey, direction: KeyDirection = .short) {
        sendMessage { w in
            w.message(F.keyInject) { k in
                k.int(1, key.rawValue)
                k.int(2, direction.rawValue)
            }
        }
    }

    /// Replaces the text in the TV's focused text field.
    func sendText(_ text: String) {
        let end = max(text.count - 1, 0)
        sendMessage { w in
            w.message(F.imeBatchEdit) { b in
                b.int(1, imeCounter)
                b.int(2, fieldCounter)
                b.message(3) { info in
                    info.int(1, 1)
                    info.message(2) { obj in
                        obj.int(1, end)
                        obj.int(2, end)
                        obj.string(3, text)
                    }
                }
            }
        }
    }

    func openLink(_ link: String) {
        sendMessage { w in w.message(F.appLinkLaunch) { a in a.string(1, link) } }
    }

    // MARK: Incoming

    private func handle(_ data: Data) {
        guard let msg = try? ProtoMessage(data) else { return }

        if msg.has(F.configure) {
            configured = true
            sendMessage { w in
                w.message(F.configure) { c in
                    c.int(1, Self.features)
                    c.message(2) { d in
                        d.string(1, "iPhone")
                        d.string(2, "Apple")
                        d.int(3, 1)
                        d.string(4, "1")
                        d.string(5, "atvremote")
                        d.string(6, "1.0.0")
                    }
                }
            }
        } else if msg.has(F.setActive) {
            sendMessage { w in w.message(F.setActive) { a in a.int(1, Self.features) } }
            onStatus?(.connected)
        } else if let ping = msg.message(F.pingRequest) {
            let value = ping.int(1) ?? 0
            sendMessage { w in w.message(F.pingResponse) { p in p.int(1, value) } }
        } else if let ime = msg.message(F.imeKeyInject) {
            if let app = ime.message(1)?.string(12), !app.isEmpty { onCurrentApp?(app) }
            if let counter = ime.message(2)?.int(1) { fieldCounter = counter }
        } else if let edit = msg.message(F.imeBatchEdit) {
            imeCounter = edit.int(1) ?? imeCounter
            fieldCounter = edit.int(2) ?? fieldCounter
        } else if let start = msg.message(F.start) {
            onPowerChange?(start.bool(1) ?? false)
        } else if msg.has(F.start) {
            onPowerChange?(false)
        } else if let volume = msg.message(F.setVolumeLevel) {
            // RemoteSetVolumeLevel: 6 = max, 7 = level, 8 = muted
            onVolumeChange?(volume.int(7) ?? 0, volume.int(6) ?? 100, volume.bool(8) ?? false)
        }
    }

    private func handleDrop(_ error: Error?) {
        connection = nil
        if !configured {
            // The TV refuses unknown certificates during/right after the TLS handshake.
            if let nwError = error as? NWError, case .posix = nwError {
                onStatus?(.disconnected(L("Телевизор недоступен. Он включён и в той же Wi-Fi сети?")))
            } else {
                onStatus?(.needsPairing)
            }
        } else {
            onStatus?(.disconnected(L("Соединение потеряно")))
        }
    }

    private func sendMessage(_ build: (inout ProtoWriter) -> Void) {
        var w = ProtoWriter()
        build(&w)
        connection?.send(w.data)
    }
}
