import Foundation
import SwiftUI
import UIKit

struct SavedTV: Codable, Identifiable, Hashable {
    var id: String { host }
    var name: String
    var host: String
}

final class AppModel: ObservableObject {
    enum Connection: Equatable {
        case idle
        case connecting
        case connected
        case pairing
        case failed(String)
    }

    @Published var connection: Connection = .idle
    @Published var pairingStatus: PairingSession.Status = .connecting
    @Published var showPairing = false
    @Published var wrongAttempts = 0
    @Published var showDevices = false
    @Published var showSettings = false
    /// Keys pressed in this session; used to pick a good moment to ask for a rating.
    @Published private(set) var sessionPresses = 0
    @Published var savedTVs: [SavedTV] = []
    @Published var current: SavedTV?
    @Published var isOn = true
    @Published var volume = 0
    @Published var volumeMax = 100
    @Published var muted = false
    @Published var currentApp: String?
    @Published var hapticsOn: Bool { didSet { defaults.set(hapticsOn, forKey: "haptics") } }

    private var remote: RemoteSession?
    private var pairing: PairingSession?
    private let defaults = UserDefaults.standard
    private var retryCount = 0

    init() {
        hapticsOn = defaults.object(forKey: "haptics") as? Bool ?? true
        if let data = defaults.data(forKey: "savedTVs"),
           let list = try? JSONDecoder().decode([SavedTV].self, from: data) {
            savedTVs = list
        }
        if let host = defaults.string(forKey: "currentHost") {
            current = savedTVs.first { $0.host == host }
        }
        if current == nil { showDevices = true }
        if let scene = ScreenshotMode.scene { setUpScreenshot(scene) }
    }

    private func setUpScreenshot(_ scene: String) {
        let tv = SavedTV(name: "Smart TV", host: "192.168.1.42")
        savedTVs = [tv, SavedTV(name: "TV Box", host: "192.168.1.57")]
        current = tv
        connection = .connected
        volume = 24
        volumeMax = 100
        showDevices = scene == "devices"
        showSettings = scene == "settings"
        if scene == "offline" {
            connection = .failed(L("Телевизор недоступен. Он включён и в той же Wi-Fi сети?"))
        }
        if scene == "pairing" {
            connection = .pairing
            pairingStatus = .waitingForCode
            showPairing = true
        }
    }

    var isConnected: Bool { connection == .connected }

    // MARK: Devices

    func select(name: String, host: String) {
        let tv = SavedTV(name: name, host: host)
        savedTVs.removeAll { $0.host == host }
        savedTVs.insert(tv, at: 0)
        current = tv
        persist()
        showDevices = false
        connect()
    }

    func forget(_ tv: SavedTV) {
        savedTVs.removeAll { $0.host == tv.host }
        if current?.host == tv.host {
            disconnect()
            current = nil
        }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(savedTVs) { defaults.set(data, forKey: "savedTVs") }
        defaults.set(current?.host, forKey: "currentHost")
    }

    // MARK: Connection

    func connect() {
        if ScreenshotMode.isOn { return }
        guard let tv = current else { showDevices = true; return }
        remote?.stop()
        connection = .connecting
        let session = RemoteSession(host: tv.host)
        session.onStatus = { [weak self] status in self?.handle(status) }
        session.onPowerChange = { [weak self] on in withAnimation(.spring()) { self?.isOn = on } }
        session.onVolumeChange = { [weak self] level, max, muted in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                self?.volume = level
                self?.volumeMax = max > 0 ? max : 100
                self?.muted = muted
            }
        }
        session.onCurrentApp = { [weak self] app in self?.currentApp = app }
        remote = session
        session.start()
    }

    func reconnectIfNeeded() {
        switch connection {
        case .idle, .failed: if current != nil { connect() }
        default: break
        }
    }

    func disconnect() {
        remote?.stop()
        remote = nil
        connection = .idle
    }

    private func handle(_ status: RemoteSession.Status) {
        switch status {
        case .connecting:
            connection = .connecting
        case .connected:
            retryCount = 0
            withAnimation(.spring()) { connection = .connected }
            AppAnalytics.log("tv_connected")
            Haptics.success(enabled: hapticsOn)
        case .needsPairing:
            startPairing()
        case .disconnected(let message):
            if connection == .connected && retryCount < 2 {
                retryCount += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.connect() }
            } else {
                connection = .failed(message)
            }
        }
    }

    // MARK: Pairing

    func startPairing() {
        guard let tv = current else { return }
        remote?.stop()
        pairing?.cancel()
        connection = .pairing
        pairingStatus = .connecting
        showPairing = true
        let session = PairingSession(host: tv.host)
        session.onStatus = { [weak self] status in
            guard let self else { return }
            withAnimation(.spring()) { self.pairingStatus = status }
            switch status {
            case .paired:
                AppAnalytics.log("tv_paired")
                Haptics.success(enabled: self.hapticsOn)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                    self.showPairing = false
                    self.connect()
                }
            case .wrongCode:
                self.wrongAttempts += 1
                Haptics.error(enabled: self.hapticsOn)
            case .failed:
                Haptics.error(enabled: self.hapticsOn)
            default:
                break
            }
        }
        pairing = session
        session.start()
    }

    func submitPairing(code: String) {
        pairing?.submit(code: code)
    }

    func cancelPairing() {
        pairing?.cancel()
        pairing = nil
        showPairing = false
        if connection == .pairing { connection = .idle }
    }

    // MARK: Commands

    /// A new visit (cold start or return from background): count key presses from zero again.
    func startNewVisit() { sessionPresses = 0 }

    func press(_ key: TVKey, haptic: Bool = true) {
        if haptic { Haptics.tap(enabled: hapticsOn) }
        remote?.send(key)
        if sessionPresses <= ReviewPolicy.pressesBeforePrompt { sessionPresses += 1 }
        if key == .power { withAnimation(.spring()) { isOn.toggle() } }
    }

    func longPress(_ key: TVKey, began: Bool) {
        if began { Haptics.heavy(enabled: hapticsOn) }
        remote?.send(key, direction: began ? .startLong : .endLong)
    }

    /// Returns false when the text can't be typed right now (non-Latin text and no open text field on the TV).
    @discardableResult
    func sendText(_ text: String) -> Bool {
        guard let remote else { return false }
        if !remote.textFieldActive && !RemoteSession.canTypeWithKeys(text) { return false }
        Haptics.tap(enabled: hapticsOn)
        remote.sendText(text)
        AppAnalytics.log("text_sent")
        return true
    }

    func open(_ app: TVApp) {
        Haptics.tap(enabled: hapticsOn)
        remote?.openLink(app.link)
    }
}

enum Haptics {
    /// 0 = soft, 1 = medium, 2 = strong (Settings).
    static var strength: Int { UserDefaults.standard.object(forKey: "hapticStrength") as? Int ?? 1 }

    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)

    static func tap(enabled: Bool) {
        guard enabled else { return }
        switch strength {
        case 0: soft.impactOccurred(intensity: 0.7)
        case 2: medium.impactOccurred()
        default: light.impactOccurred()
        }
    }
    static func heavy(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }
    static func success(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func error(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

struct TVApp: Identifiable {
    let id = UUID()
    let name: String
    let short: String
    let link: String
    let colors: [Color]

    /// Kinopoisk is a Russian service, so it is shown only when the app runs in Russian.
    static let all: [TVApp] = everyApp.filter {
        $0.short != "КП" || Bundle.main.preferredLocalizations.first == "ru"
    }

    private static let everyApp: [TVApp] = [
        TVApp(name: "YouTube", short: "YT", link: "https://www.youtube.com",
              colors: [Color(red: 1, green: 0.16, blue: 0.16), Color(red: 0.64, green: 0, blue: 0)]),
        TVApp(name: "Netflix", short: "N", link: "https://www.netflix.com/title",
              colors: [Color(red: 0.9, green: 0.04, blue: 0.08), Color(red: 0.23, green: 0, blue: 0.01)]),
        TVApp(name: "Кинопоиск", short: "КП", link: "market://launch?id=ru.kinopoisk.tv",
              colors: [Color(red: 1, green: 0.42, blue: 0), Color(red: 0.36, green: 0.12, blue: 0.82)]),
        TVApp(name: "Prime Video", short: "PV", link: "https://app.primevideo.com",
              colors: [Color(red: 0, green: 0.66, blue: 0.88), Color(red: 0.04, green: 0.16, blue: 0.29)]),
        TVApp(name: "Spotify", short: "S", link: "market://launch?id=com.spotify.tv.android",
              colors: [Color(red: 0.12, green: 0.84, blue: 0.38), Color(red: 0.03, green: 0.25, blue: 0.11)]),
        TVApp(name: "Twitch", short: "TW", link: "market://launch?id=tv.twitch.android.app",
              colors: [Color(red: 0.57, green: 0.27, blue: 1), Color(red: 0.2, green: 0.07, blue: 0.4)]),
        TVApp(name: "Google Play", short: "GP", link: "market://launch?id=com.android.vending",
              colors: [Color(red: 0.2, green: 0.66, blue: 0.33), Color(red: 0.26, green: 0.52, blue: 0.96)]),
        TVApp(name: "Disney+", short: "D+", link: "market://launch?id=com.disney.disneyplus",
              colors: [Color(red: 0.07, green: 0.24, blue: 0.62), Color(red: 0.02, green: 0.05, blue: 0.2)])
    ]
}
