import Foundation
import Network

struct DiscoveredTV: Identifiable, Hashable {
    let id: String
    let name: String
    let endpoint: NWEndpoint
}

/// Finds Android TV / Google TV devices on the local network via Bonjour.
final class TVDiscovery: ObservableObject {
    @Published private(set) var devices: [DiscoveredTV] = []
    @Published private(set) var isSearching = false
    @Published private(set) var errorText: String?

    private var browser: NWBrowser?

    func start() {
        stop()
        errorText = nil
        let params = NWParameters()
        params.includePeerToPeer = false
        let browser = NWBrowser(for: .bonjour(type: "_androidtvremote2._tcp", domain: nil), using: params)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let list: [DiscoveredTV] = results.compactMap { result in
                guard case let .service(name, _, _, _) = result.endpoint else { return nil }
                return DiscoveredTV(id: name, name: name, endpoint: result.endpoint)
            }
            DispatchQueue.main.async {
                self?.devices = list.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .ready: self?.isSearching = true
                case .failed, .cancelled: self?.isSearching = false
                case .waiting:
                    self?.errorText = L("Разрешите доступ к локальной сети: Настройки → Конфиденциальность → Локальная сеть")
                default: break
                }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }

    /// Resolves a Bonjour service to an IPv4 address string.
    static func resolveHost(_ endpoint: NWEndpoint, completion: @escaping (String?) -> Void) {
        let params = NWParameters.tcp
        if let ip = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let connection = NWConnection(to: endpoint, using: params)
        var finished = false
        let finish: (String?) -> Void = { host in
            guard !finished else { return }
            finished = true
            connection.cancel()
            DispatchQueue.main.async { completion(host) }
        }
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if case let .hostPort(host, _) = connection.currentPath?.remoteEndpoint {
                    finish(hostString(host))
                } else {
                    finish(nil)
                }
            case .failed, .cancelled:
                finish(nil)
            default:
                break
            }
        }
        let queue = DispatchQueue(label: "tvremote.resolve")
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 6) { finish(nil) }
    }

    private static func hostString(_ host: NWEndpoint.Host) -> String {
        switch host {
        case .ipv4(let address):
            return "\(address)"
        case .ipv6(let address):
            return "\(address)"
        case .name(let name, _):
            return name
        @unknown default:
            return "\(host)"
        }
    }
}
