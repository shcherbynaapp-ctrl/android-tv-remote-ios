import Foundation
import Darwin

/// HTTP and WebSocket helpers for talking to TVs on the local network.
/// TVs use self-signed certificates, so trust is accepted only for private (LAN) addresses.
final class LocalTrust: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           Net.isPrivate(challenge.protectionSpace.host), let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

enum Net {
    static let trust = LocalTrust()

    /// Session for commands (short timeout).
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 5
        c.timeoutIntervalForResource = 10
        c.waitsForConnectivity = false
        c.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: c, delegate: trust, delegateQueue: nil)
    }()

    /// Session for discovery probes (very short timeout).
    static let probe: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 1.6
        c.timeoutIntervalForResource = 2.5
        c.waitsForConnectivity = false
        c.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: c, delegate: trust, delegateQueue: nil)
    }()

    static func isPrivate(_ host: String) -> Bool {
        let p = host.split(separator: ".").compactMap { Int($0) }
        guard p.count == 4 else { return host.hasSuffix(".local") }
        return p[0] == 10 || (p[0] == 172 && (16...31).contains(p[1])) || (p[0] == 192 && p[1] == 168)
            || (p[0] == 169 && p[1] == 254) || (p[0] == 100 && (64...127).contains(p[1]))
    }

    @discardableResult
    static func request(_ url: String, method: String = "GET", body: Data? = nil, headers: [String: String] = [:],
                        session: URLSession = Net.session) async throws -> (Data, Int) {
        guard let u = URL(string: url) else { throw URLError(.badURL) }
        var r = URLRequest(url: u)
        r.httpMethod = method
        r.httpBody = body
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: r)
        return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func json(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func encode(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    /// First match of `<tag>value</tag>` in a small XML document.
    static func xml(_ text: String, _ tag: String) -> String? {
        guard let a = text.range(of: "<\(tag)>"), let b = text.range(of: "</\(tag)>", range: a.upperBound..<text.endIndex)
        else { return nil }
        return String(text[a.upperBound..<b.lowerBound])
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
    }

    /// The iPhone's Wi-Fi IPv4 address and netmask.
    static func wifiAddress() -> (ip: UInt32, mask: UInt32)? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var fallback: (UInt32, UInt32)?
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = ptr.pointee
            guard let addr = i.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET), let maskPtr = i.ifa_netmask else { continue }
            let name = String(cString: i.ifa_name)
            let ip = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let mask = maskPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            if name == "en0" { return (ip, mask) }
            if name.hasPrefix("en"), fallback == nil, isPrivate(ipString(ip)) { fallback = (ip, mask) }
        }
        return fallback
    }

    static func ipString(_ ip: UInt32) -> String {
        "\(ip >> 24 & 255).\(ip >> 16 & 255).\(ip >> 8 & 255).\(ip & 255)"
    }
}

/// A WebSocket with text messages, callbacks on the main queue.
final class WebSocket: NSObject, URLSessionWebSocketDelegate {
    var onOpen: (() -> Void)?
    var onText: ((String) -> Void)?
    var onClose: ((Error?) -> Void)?

    private var session: URLSession!
    private var task: URLSessionWebSocketTask?
    private var closed = false

    init(url: URL) {
        super.init()
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        session = URLSession(configuration: c, delegate: self, delegateQueue: .main)
        task = session.webSocketTask(with: url)
    }

    func open() {
        task?.resume()
        receive()
    }

    func send(_ text: String) {
        task?.send(.string(text)) { _ in }
    }

    func send(json: Any) {
        if let s = String(data: Net.encode(json), encoding: .utf8) { send(s) }
    }

    func close() {
        closed = true
        task?.cancel(with: .goingAway, reason: nil)
        session.invalidateAndCancel()
    }

    private func receive() {
        task?.receive { [weak self] result in
            DispatchQueue.main.async {
                guard let self, !self.closed else { return }
                switch result {
                case .success(.string(let s)): self.onText?(s); self.receive()
                case .success(.data(let d)): self.onText?(String(decoding: d, as: UTF8.self)); self.receive()
                case .success: self.receive()
                case .failure(let e): self.finish(e)
                }
            }
        }
    }

    private func finish(_ error: Error?) {
        guard !closed else { return }
        closed = true
        onClose?(error)
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        onOpen?()
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        finish(nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { finish(error) }
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        Net.trust.urlSession(session, didReceive: challenge, completionHandler: completionHandler)
    }
}
