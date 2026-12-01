import SwiftUI
import StoreKit

/// Asks for a rating on the second launch (and once more later if postponed).
enum ReviewPolicy {
    private static let launchesKey = "launchCount"
    private static let doneKey = "reviewPromptDone"
    private static let nextKey = "reviewPromptNextLaunch"

    /// Call once per app launch.
    static func registerLaunch() {
        let d = UserDefaults.standard
        d.set(d.integer(forKey: launchesKey) + 1, forKey: launchesKey)
    }

    static var shouldPrompt: Bool {
        let d = UserDefaults.standard
        guard !d.bool(forKey: doneKey) else { return false }
        let next = d.object(forKey: nextKey) as? Int ?? 2
        return d.integer(forKey: launchesKey) >= next
    }

    static func postpone() {
        let d = UserDefaults.standard
        if d.object(forKey: nextKey) != nil {
            d.set(true, forKey: doneKey)          // asked twice already: stop asking
        } else {
            d.set(d.integer(forKey: launchesKey) + 4, forKey: nextKey)
        }
    }

    static func finish() { UserDefaults.standard.set(true, forKey: doneKey) }
}

struct ReviewPromptView: View {
    var onRate: () -> Void
    var onLater: () -> Void

    @State private var appeared = false
    @State private var litStars = 0

    var body: some View {
        ZStack {
            Color.black.opacity(appeared ? 0.6 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: onLater)

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Neon.violet.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: 80))
                        .frame(width: 160, height: 160)
                        .blur(radius: 10)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(LinearGradient(colors: [Neon.magenta, Neon.violet], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Neon.magenta, radius: 16)
                        .scaleEffect(appeared ? 1 : 0.3)
                        .rotationEffect(.degrees(appeared ? 0 : -30))
                }
                .frame(height: 110)

                Text(L("Нравится пульт?"))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Neon.ink)
                Text(L("Ваша оценка очень помогает нам развивать приложение. Это займёт всего пару секунд."))
                    .font(.system(size: 15))
                    .foregroundStyle(Neon.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    ForEach(1...5, id: \.self) { i in
                        Image(systemName: "star.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(i <= litStars ? Color.yellow : Neon.line)
                            .shadow(color: i <= litStars ? .yellow.opacity(0.8) : .clear, radius: 10)
                            .scaleEffect(i <= litStars ? 1.15 : 0.85)
                            .animation(.spring(response: 0.35, dampingFraction: 0.45), value: litStars)
                    }
                }
                .padding(.vertical, 4)

                Button(action: onRate) {
                    Text(L("Оценить"))
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(Neon.base)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [Neon.cyan, Neon.violet], startPoint: .leading, endPoint: .trailing)))
                        .shadow(color: Neon.cyan.opacity(0.5), radius: 16)
                }
                .buttonStyle(SpringPressStyle())

                Button(L("Позже"), action: onLater)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Neon.muted)
            }
            .padding(24)
            .frame(maxWidth: 360)
            .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).stroke(Neon.cyan.opacity(0.3)))
            .shadow(color: Neon.violet.opacity(0.4), radius: 40)
            .padding(24)
            .scaleEffect(appeared ? 1 : 0.85)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.75)) { appeared = true }
            for i in 1...5 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(i) * 0.12) { litStars = i }
            }
        }
    }
}
