import StoreKit
import SwiftUI

/// When to ask for a rating (rating-prompt.md, adapted for a remote).
///
/// We count "good moments": a TV connected and the remote really used (every 30 key
/// presses count as one more). The card shows after the 2nd good moment. "Not now" waits
/// 3, 5, 8, 12, 20 more and at least 20 hours, then stops. "Rate" pauses until the next
/// app version and at least 120 days, because iOS may not have shown its window.
enum Engagement {
    private static var presses = 0
    private static var connectedThisLaunch = false

    static func connected() {
        guard !connectedThisLaunch else { return }
        connectedThisLaunch = true
        presses = 0
    }

    static func pressed() {
        guard connectedThisLaunch else { return }
        presses += 1
        if presses == 12 || presses % 30 == 0 { ReviewPolicy.scanned() }
    }
}

enum ReviewPolicy {
    private static let scansKey = "goodMoments"
    private static let doneKey = "reviewPromptDone"
    private static let nextKey = "reviewPromptNextScan"
    private static let askedKey = "reviewPromptAsked"
    private static let lastKey = "reviewPromptLastDate"
    private static let ratedDateKey = "reviewRatedDate"
    private static let ratedVersionKey = "reviewRatedVersion"
    private static let gaps = [3, 5, 8, 12, 20]
    private static let rateCooldown: TimeInterval = 120 * 24 * 3600

    /// Good moments before the first prompt.
    static let scansBeforePrompt = 2

    /// Call after every good moment.
    static func scanned() {
        let d = UserDefaults.standard
        d.set(d.integer(forKey: scansKey) + 1, forKey: scansKey)
    }

    static var shouldPrompt: Bool {
        let d = UserDefaults.standard
        guard !ScreenshotMode.isOn, !d.bool(forKey: doneKey) else { return false }
        let next = d.object(forKey: nextKey) as? Int ?? scansBeforePrompt
        guard d.integer(forKey: scansKey) >= next else { return false }
        if let last = d.object(forKey: lastKey) as? Date, Date().timeIntervalSince(last) < 20 * 3600 { return false }
        if let rated = d.object(forKey: ratedDateKey) as? Date {
            if d.string(forKey: ratedVersionKey) == AppStoreInfo.currentVersion { return false }
            if Date().timeIntervalSince(rated) < rateCooldown { return false }
        }
        return true
    }

    static func markShown() {
        UserDefaults.standard.set(Date(), forKey: lastKey)
        AppAnalytics.log("review_prompt_shown")
    }

    static func postpone() {
        let d = UserDefaults.standard
        let asked = d.integer(forKey: askedKey)
        d.set(asked + 1, forKey: askedKey)
        if asked >= gaps.count {
            d.set(true, forKey: doneKey)
        } else {
            d.set(d.integer(forKey: scansKey) + gaps[asked], forKey: nextKey)
        }
        AppAnalytics.log("review_prompt_later")
    }

    /// "Rate" in the card or the menu button.
    static func rated() {
        let d = UserDefaults.standard
        d.set(Date(), forKey: ratedDateKey)
        d.set(AppStoreInfo.currentVersion, forKey: ratedVersionKey)
        d.set(0, forKey: askedKey)
        d.set(d.integer(forKey: scansKey) + gaps[0], forKey: nextKey)
        AppAnalytics.log("review_prompt_rate")
    }
}

/// The app's page in the App Store, found by bundle ID (no hard-coded Apple ID),
/// and the newest released version for the "update available" prompt.
@MainActor
final class AppStoreInfo: ObservableObject {
    nonisolated static var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    @Published private(set) var appID: String? = UserDefaults.standard.string(forKey: "appStoreID")
    @Published var updateVersion: String?
    private var lastCheck = Date.distantPast

    var writeReviewURL: URL? { appID.flatMap { URL(string: "https://apps.apple.com/app/id\($0)?action=write-review") } }
    var pageURL: URL? { appID.flatMap { URL(string: "https://apps.apple.com/app/id\($0)") } }

    /// Looks up the App Store at most every 6 hours.
    func refresh() async {
        guard !ScreenshotMode.isOn, Date().timeIntervalSince(lastCheck) > 6 * 3600,
              let bundle = Bundle.main.bundleIdentifier else { return }
        lastCheck = Date()
        var c = URLComponents(string: "https://itunes.apple.com/lookup")!
        c.queryItems = [URLQueryItem(name: "bundleId", value: bundle),
                        URLQueryItem(name: "country", value: Locale.current.region?.identifier ?? "US"),
                        URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
        guard let url = c.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let app = (json["results"] as? [[String: Any]])?.first else { return }
        if let id = app["trackId"] as? Int {
            appID = String(id)
            UserDefaults.standard.set(appID, forKey: "appStoreID")
        }
        guard let store = app["version"] as? String, Self.isNewer(store, than: Self.currentVersion) else { return }
        let key = "updateSnoozed-\(store)"
        if let snoozed = UserDefaults.standard.object(forKey: key) as? Date,
           Date().timeIntervalSince(snoozed) < 3 * 24 * 3600 { return }
        updateVersion = store
    }

    func snoozeUpdate() {
        if let v = updateVersion { UserDefaults.standard.set(Date(), forKey: "updateSnoozed-\(v)") }
        updateVersion = nil
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}

/// Our "Like the app?" card. Any star or "Rate" calls the system rating window.
struct ReviewPromptView: View {
    var onRate: () -> Void
    var onLater: () -> Void
    @State private var lit = 0

    var body: some View {
        VStack(spacing: 18) {
            Image(uiImage: UIImage(named: "AppIcon") ?? UIImage())
                .resizable().frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            VStack(spacing: 6) {
                Text("Like the app?").font(.title2.bold())
                Text("Your rating really helps us improve the app. It takes just a couple of seconds.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            HStack(spacing: 12) {
                ForEach(1...5, id: \.self) { i in
                    Button(action: onRate) {
                        Image(systemName: "star.fill").font(.system(size: 30))
                            .foregroundStyle(i <= lit ? Color.yellow : Color.secondary.opacity(0.25))
                            .scaleEffect(i <= lit ? 1.05 : 0.9)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(i)")
                }
            }
            Button(action: onRate) {
                Text("Rate").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            Button("Not now", action: onLater).foregroundStyle(.secondary)
        }
        .padding(24)
        .onAppear {
            for i in 1...5 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 + Double(i) * 0.1) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { lit = i }
                }
            }
        }
    }
}
