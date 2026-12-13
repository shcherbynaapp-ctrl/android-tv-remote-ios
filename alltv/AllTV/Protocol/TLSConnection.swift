import Foundation
import Network
import Security

/// A TLS connection (with client certificate) that sends and receives
/// varint-length-prefixed protobuf frames. All callbacks arrive on the main queue.
final class TLSConnection {
    enum Event {
        case ready
        case failed(Error)
        case closed
    }

    var onEvent: ((Event) -> Void)?
    var onMessage: ((Data) -> Void)?

    var serverCertificate: SecCertificate? { certBox.certificate }

    private let connection: NWConnection
    private let queue = DispatchQueue(label: "tvremote.tls")
    private let certBox: CertBox
    private var frames = FrameBuffer()
    private var finished = false

    private final class CertBox { var certificate: SecCertificate? }

    init(host: String, port: UInt16, identity: SecIdentity) {
        let box = CertBox()
        let tls = NWProtocolTLS.Options()
        let sec = tls.securityProtocolOptions
        if let secIdentity = sec_identity_create(identity) {
            sec_protocol_options_set_local_identity(sec, secIdentity)
        }
        sec_protocol_options_set_min_tls_protocol_version(sec, .TLSv12)
        // The TV uses a self-signed certificate: accept it and remember it for the pairing hash.
        sec_protocol_options_set_verify_block(sec, { _, trust, complete in
            let secTrust = sec_trust_copy_ref(trust).takeRetainedValue()
            if let chain = SecTrustCopyCertificateChain(secTrust) as? [SecCertificate], let leaf = chain.first {
                box.certificate = leaf
            }
            complete(true)
        }, queue)

        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 8
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        tcp.noDelay = true

        let params = NWParameters(tls: tls, tcp: tcp)
        params.includePeerToPeer = false
        self.certBox = box
        self.connection = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: port) ?? 6466,
            using: params
        )
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.emit(.ready)
                self.receive()
            case .waiting(let error):
                self.fail(error)
            case .failed(let error):
                self.fail(error)
            case .cancelled:
                self.finish(.closed)
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    func send(_ payload: Data) {
        connection.send(content: ProtoWriter.frame(payload), completion: .contentProcessed { _ in })
    }

    func cancel() {
        queue.async { self.finished = true }
        connection.cancel()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.frames.append(data)
                while let frame = self.frames.nextFrame() {
                    DispatchQueue.main.async { self.onMessage?(frame) }
                }
            }
            if let error { self.fail(error); return }
            if isComplete { self.finish(.closed); self.connection.cancel(); return }
            self.receive()
        }
    }

    private func fail(_ error: Error) {
        finish(.failed(error))
        connection.cancel()
    }

    // Called on `queue`.
    private func finish(_ event: Event) {
        guard !finished else { return }
        finished = true
        emit(event)
    }

    private func emit(_ event: Event) {
        DispatchQueue.main.async { self.onEvent?(event) }
    }
}
