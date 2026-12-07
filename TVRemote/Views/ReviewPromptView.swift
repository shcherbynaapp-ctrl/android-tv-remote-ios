import SwiftUI
import StoreKit

/// When to ask for a rating.
///
/// A "launch" is a visit: a cold start or a return from the background.
/// From the 2nd launch, once the remote has really been used in this session
/// (a "happy moment"). If the person taps "Not now", we ask again later with
/// growing gaps (3, 5, 8, 12, 20 launches, at least a day apart).
///
/// After "Rate" we can't know whether iOS actually showed its rating window
/// (it silently skips it after a rating or 3 times a year), so we don't stop
/// for good: we skip the rest of this app version and wait at least 120 days.
enum ReviewPolicy {
    private static let launchesKey = "launchCount"
    private static let doneKey = "reviewPromptDone"
    private static let nextKey = "reviewPromptNextLaunch"
    private static let askedKey = "reviewPromptAsked"
    private static let lastKey = "reviewPromptLastDate"
    private static let ratedDateKey = "reviewRatedDate"
    private static let ratedVersionKey = "reviewRatedVersion"
    private static let migratedKey = "reviewPolicyV2"
    private static let gaps = [3, 5, 8, 12, 20]
    private static let rateCooldown: TimeInterval = 120 * 24 * 3600

    private static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /// App Store Apple ID of Universal TV Remote: Smart (com.atv.universalremote).
    static let appStoreID = "6844059951"

    /// Opens the "Write a review" page in the App Store. Unlike requestReview(),
    /// iOS never silently ignores this, so it is what a "Rate the app" button should use.
    static let writeReviewURL = URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")!

    /// Button presses in one session before we ask.
    static let pressesBeforePrompt = 12

    /// Call once per visit: a cold start or a return from the background.
    static func registerLaunch() {
        let d = UserDefaults.standard
        migrate(d)
        d.set(d.integer(forKey: launchesKey) + 1, forKey: launchesKey)
    }

    /// Version 1.0 stopped asking for good after "Rate". Turn that into the
    /// new "rated" state; a stop after 6 "Not now" answers stays as it is.
    private static func migrate(_ d: UserDefaults) {
        guard !d.bool(forKey: migratedKey) else { return }
        d.set(true, forKey: migratedKey)
        if d.bool(forKey: doneKey), d.integer(forKey: askedKey) <= gaps.count {
            d.set(false, forKey: doneKey)
            d.set(Date(), forKey: ratedDateKey)
            d.set("1.0", forKey: ratedVersionKey)
        }
    }

    static var shouldPrompt: Bool {
        let d = UserDefaults.standard
        guard !d.bool(forKey: doneKey) else { return false }
        let next = d.object(forKey: nextKey) as? Int ?? 2
        guard d.integer(forKey: launchesKey) >= next else { return false }
        if let last = d.object(forKey: lastKey) as? Date, Date().timeIntervalSince(last) < 20 * 3600 { return false }
        if let rated = d.object(forKey: ratedDateKey) as? Date {
            if d.string(forKey: ratedVersionKey) == appVersion { return false }
            if Date().timeIntervalSince(rated) < rateCooldown { return false }
        }
        return true
    }

    static func markShown() {
        UserDefaults.standard.set(Date(), forKey: lastKey)
    }

    static func postpone() {
        let d = UserDefaults.standard
        let asked = d.integer(forKey: askedKey)
        d.set(asked + 1, forKey: askedKey)
        if asked >= gaps.count {
            d.set(true, forKey: doneKey) // asked enough times: stop
        } else {
            d.set(d.integer(forKey: launchesKey) + gaps[asked], forKey: nextKey)
        }
    }

    /// The person chose to rate ("Rate" in the prompt or the Settings button).
    /// Pause, don't stop: iOS may not have shown its window at all.
    static func rated() {
        let d = UserDefaults.standard
        d.set(Date(), forKey: ratedDateKey)
        d.set(appVersion, forKey: ratedVersionKey)
        d.set(0, forKey: askedKey)
        d.set(d.integer(forKey: launchesKey) + gaps[0], forKey: nextKey)
    }
}

struct ReviewPromptView: View {
    var onRate: () -> Void
    var onLater: () -> Void

    @EnvironmentObject var model: AppModel
    @State private var appeared = false
    @State private var litStars = 0
    @State private var chosen = 0
    @State private var drag: CGFloat = 0
    @State private var finished = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(appeared ? 0.45 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: close)

            VStack(spacing: 16) {
                Capsule().fill(Neon.line).frame(width: 38, height: 5).padding(.top, 2)

                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.1, green: 0.1, blue: 0.2), Neon.base], startPoint: .top, endPoint: .bottom))
                        .frame(width: 68, height: 68)
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Neon.cyan.opacity(0.45)))
                        .shadow(color: Neon.cyan.opacity(0.35), radius: 16)
                    Image(systemName: "av.remote")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(LinearGradient(colors: [Neon.cyan, Neon.magenta], startPoint: .top, endPoint: .bottom))
                }
                .scaleEffect(appeared ? 1 : 0.6)

                VStack(spacing: 6) {
                    Text(L("Нравится пульт?"))
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Neon.ink)
                    Text(L("Ваша оценка очень помогает нам развивать приложение. Это займёт всего пару секунд."))
                        .font(.system(size: 14))
                        .foregroundStyle(Neon.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 12) {
                    ForEach(1...5, id: \.self) { i in
                        let lit = i <= max(litStars, chosen)
                        Button {
                            Haptics.tap(enabled: model.hapticsOn)
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { chosen = i }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: rate)
                        } label: {
                            Image(systemName: "star.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(lit ? Color(red: 1, green: 0.8, blue: 0.25) : Color.white.opacity(0.12))
                                .shadow(color: lit ? Color.yellow.opacity(0.6) : .clear, radius: 8)
                                .scaleEffect(i == chosen ? 1.25 : (lit ? 1.05 : 0.9))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(i)")
                        .animation(.spring(response: 0.35, dampingFraction: 0.55), value: litStars)
                    }
                }
                .padding(.vertical, 2)

                Button(action: rate) {
                    Text(L("Оценить"))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(Neon.base)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Capsule().fill(Neon.cyan))
                        .shadow(color: Neon.cyan.opacity(0.45), radius: 14)
                }
                .buttonStyle(SpringPressStyle())

                Button(L("Не сейчас"), action: close)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Neon.muted)
                    .padding(.bottom, 4)
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 18)
            .frame(maxWidth: 440)
            .background(
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(Color(red: 0.06, green: 0.065, blue: 0.11))
                    .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .stroke(LinearGradient(colors: [Neon.cyan.opacity(0.35), Neon.line], startPoint: .top, endPoint: .bottom)))
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 10)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .offset(y: appeared ? max(0, drag) : 500)
            .gesture(
                DragGesture()
                    .onChanged { drag = $0.translation.height }
                    .onEnded { value in
                        if value.translation.height > 90 { close() } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { drag = 0 }
                        }
                    }
            )
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { appeared = true }
            for i in 1...5 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45 + Double(i) * 0.1) { litStars = i }
            }
        }
    }

    private func rate() {
        guard !finished else { return }
        finished = true
        onRate()
    }

    private func close() {
        guard !finished else { return }
        finished = true
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { appeared = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: onLater)
    }
}
