import Foundation
import Network

/// Pairing over port 6467 ("polo" protocol). The TV shows a 6-character code
/// that the user types in; after that the TV trusts our client certificate.
final class PairingSession {
    enum Status: Equatable {
        case connecting
        case waitingForCode
        case verifying
        case wrongCode
        case paired
        case failed(String)
    }

    var onStatus: ((Status) -> Void)?

    private let host: String
    private let clientName: String
    private var connection: TLSConnection?
    private var done = false

    // OuterMessage field numbers
    private enum F {
        static let version = 1, status = 2
        static let pairingRequest = 10, pairingRequestAck = 11
        static let options = 20, configuration = 30, configurationAck = 31
        static let secret = 40, secretAck = 41
    }
    private static let hexEncoding = 3, codeLength = 6, roleInput = 1

    init(host: String, clientName: String = "TV Remote (iPhone)") {
        self.host = host
        self.clientName = clientName
    }

    func start() {
        guard let id = ClientIdentity.shared else {
            report(.failed(L("App certificate not found")))
            return
        }
        report(.connecting)
        let conn = TLSConnection(host: host, port: 6467, identity: id.identity)
        conn.onEvent = { [weak self] event in
            guard let self else { return }
            switch event {
            case .ready:
                self.send { w in
                    w.message(F.pairingRequest) { r in
                        r.string(1, "atvremote")
                        r.string(2, self.clientName)
                    }
                }
            case .failed(let error):
                self.report(.failed(String(format: L("Couldn’t connect to the TV (%@)"), error.localizedDescription)))
            case .closed:
                self.report(.failed(L("The TV closed the connection")))
            }
        }
        conn.onMessage = { [weak self] data in self?.handle(data) }
        connection = conn
        conn.start()
    }

    func submit(code: String) {
        guard let conn = connection,
              let client = ClientIdentity.shared?.certificate,
              let server = conn.serverCertificate else {
            report(.failed(L("No connection to the TV")))
            return
        }
        guard let secret = PairingCrypto.secret(code: code, client: client, server: server) else {
            // Checksum mismatch: wrong code, let the user try again.
            onStatus?(.wrongCode)
            return
        }
        onStatus?(.verifying)
        send { w in w.message(F.secret) { s in s.bytes(1, secret) } }
    }

    func cancel() {
        done = true
        connection?.onEvent = nil
        connection?.cancel()
        connection = nil
    }

    private func handle(_ data: Data) {
        guard let msg = try? ProtoMessage(data) else { return }
        let status = msg.int(F.status) ?? 200
        guard status == 200 else {
            report(.failed(status == 402 ? L("Wrong code, try again.") : String(format: L("The TV declined pairing (code %d)"), status)))
            return
        }
        if msg.has(F.pairingRequestAck) {
            send { w in
                w.message(F.options) { o in
                    o.message(1) { e in e.int(1, Self.hexEncoding); e.int(2, Self.codeLength) }
                    o.int(3, Self.roleInput)
                }
            }
        } else if msg.has(F.options) {
            send { w in
                w.message(F.configuration) { c in
                    c.message(1) { e in e.int(1, Self.hexEncoding); e.int(2, Self.codeLength) }
                    c.int(2, Self.roleInput)
                }
            }
        } else if msg.has(F.configurationAck) {
            onStatus?(.waitingForCode)
        } else if msg.has(F.secretAck) {
            report(.paired)
            cancel()
        }
    }

    private func send(_ build: (inout ProtoWriter) -> Void) {
        var w = ProtoWriter()
        w.int(F.version, 2)
        w.int(F.status, 200)
        build(&w)
        connection?.send(w.data)
    }

    private func report(_ status: Status) {
        guard !done else { return }
        if case .paired = status { done = true }
        if case .failed = status { done = true; connection?.cancel() }
        onStatus?(status)
    }
}
