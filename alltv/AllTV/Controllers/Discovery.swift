import Foundation
import Network

/// Finds TVs on the Wi-Fi network:
/// 1. Bonjour: Google TV / Android TV remote service and AirPlay receivers (most 2018+ TVs);
/// 2. a quick scan of the local subnet for the HTTP APIs of Samsung, LG, Roku, Sony and Vizio.
@MainActor
final class TVDiscovery: ObservableObject {
    @Published private(set) var found: [TVDevice] = []
    @Published private(set) var isScanning = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var permissionProblem = false

    private var browsers: [NWBrowser] = []
    private var scanTask: Task<Void, Never>?

    func start() {
        stop()
        found = []
        isScanning = true
        progress = 0
        permissionProblem = false
        browse("_androidtvremote2._tcp")
        browse("_airplay._tcp")
        scanTask = Task { [weak self] in
            await self?.scanSubnet()
            await MainActor.run {
                self?.progress = 1
                self?.isScanning = false
            }
        }
    }

    func stop() {
        browsers.forEach { $0.cancel() }
        browsers = []
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    private func add(_ device: TVDevice) {
        // One entry per TV: Google TV wins over Sony IP control; a real name wins over a generic one.
        if let i = found.firstIndex(where: { $0.host == device.host }) {
            let old = found[i]
            if old.platform == device.platform || (old.platform == .androidTV && device.platform == .sony) {
                if old.name.hasPrefix("TV ") && !device.name.hasPrefix("TV ") { found[i].name = device.name }
                if old.model.isEmpty { found[i].model = device.model }
                return
            }
            if device.platform == .androidTV && old.platform == .sony {
                found[i] = TVDevice(name: old.name, model: old.model, host: device.host, platform: .androidTV)
                return
            }
        }
        found.append(device)
    }

    // MARK: Bonjour

    private func browse(_ type: String) {
        let params = NWParameters()
        params.includePeerToPeer = false
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: params)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            for result in results {
                guard case let .service(name, _, _, _) = result.endpoint else { continue }
                var txt: [String: String] = [:]
                if case let .bonjour(record) = result.metadata { txt = record.dictionary }
                let platform: TVPlatform?
                if type == "_androidtvremote2._tcp" {
                    platform = .androidTV
                } else {
                    platform = Self.platform(manufacturer: (txt["manufacturer"] ?? "") + " " + (txt["model"] ?? ""))
                }
                guard let platform else { continue }
                Self.resolve(result.endpoint) { host in
                    guard let host else { return }
                    Task { @MainActor in
                        self?.add(TVDevice(name: name, model: txt["model"] ?? "", host: host, platform: platform))
                    }
                }
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .waiting = state { Task { @MainActor in self?.permissionProblem = true } }
        }
        browser.start(queue: .main)
        browsers.append(browser)
    }

    nonisolated private static func platform(manufacturer: String) -> TVPlatform? {
        let m = manufacturer.lowercased()
        if m.contains("samsung") { return .samsung }
        if m.contains("lg") { return .lg }
        if m.contains("roku") { return .roku }
        if m.contains("vizio") { return .vizio }
        return nil  // Sony / Philips / TCL AirPlay TVs are Google TVs: found through their own service.
    }

    /// Resolves a Bonjour endpoint to an IPv4 address.
    nonisolated static func resolve(_ endpoint: NWEndpoint, completion: @escaping (String?) -> Void) {
        let params = NWParameters.tcp
        if let ip = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options { ip.version = .v4 }
        let connection = NWConnection(to: endpoint, using: params)
        let queue = DispatchQueue(label: "alltv.resolve")
        var done = false
        let finish: (String?) -> Void = { host in
            guard !done else { return }
            done = true
            connection.cancel()
            completion(host)
        }
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if case let .hostPort(host, _) = connection.currentPath?.remoteEndpoint, case let .ipv4(a) = host {
                    finish("\(a)".components(separatedBy: "%").first)
                } else { finish(nil) }
            case .failed, .cancelled: finish(nil)
            default: break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 6) { finish(nil) }
    }

    // MARK: Subnet scan

    private func scanSubnet() async {
        guard let (ip, mask) = Net.wifiAddress() else { return }
        // Scan our /24 (home networks), even when the netmask is wider.
        let effective = max(mask, 0xFFFF_FF00)
        let net = ip & effective
        let hosts = (1..<255).map { net | UInt32($0) }.filter { $0 != ip }
        var done = 0
        var next = 0
        await withTaskGroup(of: [TVDevice].self) { group in
            while next < min(48, hosts.count) {
                let h = Net.ipString(hosts[next])
                group.addTask { await Self.probe(h) }
                next += 1
            }
            while let devices = await group.next() {
                if Task.isCancelled { group.cancelAll(); break }
                done += 1
                devices.forEach { add($0) }
                progress = Double(done) / Double(hosts.count)
                if next < hosts.count {
                    let h = Net.ipString(hosts[next])
                    group.addTask { await Self.probe(h) }
                    next += 1
                }
            }
        }
    }

    nonisolated static func probe(_ host: String) async -> [TVDevice] {
        async let samsung = probeSamsung(host)
        async let roku = probeRoku(host)
        async let lg = probeLG(host)
        async let sony = probeSony(host)
        async let vizio = probeVizio(host)
        async let android = tcpOpen(host, 6466)
        var list = [await samsung, await roku, await lg, await sony, await vizio].compactMap { $0 }
        if await android { list.append(TVDevice(name: "TV \(host)", model: "", host: host, platform: .androidTV)) }
        return list
    }

    nonisolated private static func probeSamsung(_ host: String) async -> TVDevice? {
        guard let (data, code) = try? await Net.request("http://\(host):8001/api/v2/", session: Net.probe), code == 200,
              let device = Net.json(data)?["device"] as? [String: Any] else { return nil }
        let name = (device["name"] as? String ?? "Samsung TV").replacingOccurrences(of: "&quot;", with: "\"")
        return TVDevice(name: name, model: device["modelName"] as? String ?? "", host: host, platform: .samsung)
    }

    nonisolated private static func probeRoku(_ host: String) async -> TVDevice? {
        guard let (data, code) = try? await Net.request("http://\(host):8060/query/device-info", session: Net.probe),
              code == 200 else { return nil }
        let xml = String(decoding: data, as: UTF8.self)
        guard xml.contains("<device-info") else { return nil }
        let name = Net.xml(xml, "user-device-name").flatMap { $0.isEmpty ? nil : $0 }
            ?? Net.xml(xml, "friendly-device-name") ?? "Roku"
        return TVDevice(name: name, model: Net.xml(xml, "friendly-model-name") ?? "", host: host, platform: .roku)
    }

    nonisolated private static func probeLG(_ host: String) async -> TVDevice? {
        guard let (data, _) = try? await Net.request("http://\(host):3000/", session: Net.probe),
              String(decoding: data, as: UTF8.self).lowercased().contains("hello world") else { return nil }
        return TVDevice(name: "LG TV", model: "webOS", host: host, platform: .lg)
    }

    nonisolated private static func probeSony(_ host: String) async -> TVDevice? {
        let body = Net.encode(["method": "getInterfaceInformation", "id": 1, "params": [], "version": "1.0"])
        guard let (data, code) = try? await Net.request("http://\(host)/sony/system", method: "POST", body: body,
                                                        headers: ["Content-Type": "application/json"], session: Net.probe),
              code == 200, let info = (Net.json(data)?["result"] as? [Any])?.first as? [String: Any],
              (info["productCategory"] as? String) == "tv" else { return nil }
        let model = info["modelName"] as? String ?? ""
        return TVDevice(name: "Sony \(model)".trimmingCharacters(in: .whitespaces), model: model, host: host, platform: .sony)
    }

    nonisolated private static func probeVizio(_ host: String) async -> TVDevice? {
        for port in [7345, 9000] {
            if let (data, code) = try? await Net.request("https://\(host):\(port)/state/device/deviceinfo", session: Net.probe),
               code == 200, let item = (Net.json(data)?["ITEMS"] as? [[String: Any]])?.first,
               let value = item["VALUE"] as? [String: Any] {
                return TVDevice(name: value["NAME"] as? String ?? "Vizio TV", model: value["MODEL_NAME"] as? String ?? "",
                                host: host, platform: .vizio)
            }
        }
        return nil
    }

    /// True if a TCP connection to host:port succeeds within 1.5 s.
    nonisolated static func tcpOpen(_ host: String, _ port: UInt16) async -> Bool {
        await withCheckedContinuation { cont in
            let c = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
            let q = DispatchQueue(label: "alltv.tcp")
            var done = false
            let finish: (Bool) -> Void = { ok in
                guard !done else { return }
                done = true
                c.cancel()
                cont.resume(returning: ok)
            }
            c.stateUpdateHandler = { state in
                switch state {
                case .ready: finish(true)
                case .failed, .waiting, .cancelled: finish(false)
                default: break
                }
            }
            c.start(queue: q)
            q.asyncAfter(deadline: .now() + 1.5) { finish(false) }
        }
    }
}
