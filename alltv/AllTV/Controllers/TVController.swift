import Foundation

enum CodeKind: Equatable {
    case hex6      // Google TV / Android TV
    case pin4      // Vizio
    case psk       // Sony Pre-Shared Key
}

enum ConnectionStatus: Equatable {
    case idle
    case connecting
    case waitingForApproval
    case needsCode(CodeKind, wrong: Bool)
    case connected
    case failed(String)

    var isConnected: Bool { self == .connected }
}

enum ControllerEvent {
    case status(ConnectionStatus)
    case volume(level: Int, max: Int, muted: Bool)
    case muted(Bool)
    case nowPlaying(String)
    case power(Bool)
}

/// One TV protocol. Methods are called on the main queue and events are delivered on it.
protocol TVController: AnyObject {
    var onEvent: ((ControllerEvent) -> Void)? { get set }
    func connect()
    func disconnect()
    func send(_ key: RemoteKey)
    func sendText(_ text: String)
    func launch(_ app: StreamingApp)
    func submitCode(_ code: String)
}

extension TVController {
    func emit(_ event: ControllerEvent) {
        if Thread.isMainThread { onEvent?(event) } else { DispatchQueue.main.async { self.onEvent?(event) } }
    }
}

enum Controllers {
    static func make(for device: TVDevice) -> TVController {
        switch device.platform {
        case .samsung: return SamsungController(device: device)
        case .lg: return LGController(device: device)
        case .androidTV: return AndroidTVController(device: device)
        case .roku: return RokuController(device: device)
        case .sony: return SonyController(device: device)
        case .vizio: return VizioController(device: device)
        }
    }
}
