import SwiftUI

enum Theme {
    static let cyan = Color(red: 0.13, green: 0.83, blue: 0.93)
    static let violet = Color(red: 0.55, green: 0.36, blue: 0.96)
    static let pink = Color(red: 0.96, green: 0.33, blue: 0.62)
    static let red = Color(red: 1.0, green: 0.27, blue: 0.33)
    static let green = Color(red: 0.25, green: 0.88, blue: 0.55)
    static let amber = Color(red: 1.0, green: 0.74, blue: 0.25)
    static let surface = Color.white.opacity(0.07)
    static let stroke = Color.white.opacity(0.10)
    static let accent = LinearGradient(colors: [cyan, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let lcd = LinearGradient(colors: [Color(red: 0.03, green: 0.09, blue: 0.13), Color(red: 0.05, green: 0.05, blue: 0.14)],
                                    startPoint: .top, endPoint: .bottom)
}

/// Deep night background with two slowly drifting glows.
struct AppBackground: View {
    @State private var drift = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.03, blue: 0.07), Color(red: 0.05, green: 0.06, blue: 0.13)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(Theme.violet.opacity(0.28)).frame(width: 420).blur(radius: 120)
                .offset(x: drift ? -120 : -60, y: drift ? -300 : -240)
            Circle().fill(Theme.cyan.opacity(0.20)).frame(width: 380).blur(radius: 120)
                .offset(x: drift ? 140 : 90, y: drift ? 320 : 260)
        }
        .ignoresSafeArea()
        .onAppear {
            guard !ScreenshotMode.isOn else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

/// Press feedback for every remote button: squeeze, brighten and glow.
struct PressStyle: ButtonStyle {
    var glow: Color = Theme.cyan

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .brightness(configuration.isPressed ? 0.12 : 0)
            .shadow(color: glow.opacity(configuration.isPressed ? 0.7 : 0), radius: configuration.isPressed ? 14 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// Round glassy key.
struct KeyFace<Content: View>: View {
    var size: CGFloat = 56
    var tint: Color? = nil
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(
                    LinearGradient(colors: [Color.white.opacity(0.13), Color.white.opacity(0.04)],
                                   startPoint: .top, endPoint: .bottom)))
            Circle().strokeBorder(Theme.stroke, lineWidth: 1)
            content.foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }
}

/// A remote key with an SF Symbol.
struct RemoteKeyButton: View {
    @EnvironmentObject var remote: RemoteModel
    let key: RemoteKey
    let symbol: String
    var size: CGFloat = 56
    var tint: Color? = nil
    var label: LocalizedStringKey

    var body: some View {
        Button { remote.press(key) } label: {
            KeyFace(size: size, tint: tint) {
                Image(systemName: symbol).font(.system(size: size * 0.36, weight: .semibold))
            }
        }
        .buttonStyle(PressStyle(glow: tint ?? Theme.cyan))
        .accessibilityLabel(label)
    }
}

/// Small rounded capsule with a platform name, coloured per platform.
struct PlatformBadge: View {
    let platform: TVPlatform

    var body: some View {
        Text(platform.short)
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .tracking(0.8)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(platform.tint.opacity(0.18)))
            .overlay(Capsule().strokeBorder(platform.tint.opacity(0.5), lineWidth: 1))
            .foregroundStyle(platform.tint)
    }
}

/// Coloured dot with a pulsing ring.
struct StatusDot: View {
    let status: ConnectionStatus
    @State private var pulse = false

    var color: Color {
        switch status {
        case .connected: return Theme.green
        case .connecting, .waitingForApproval, .needsCode: return Theme.amber
        case .failed: return Theme.red
        case .idle: return .gray
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.35)).frame(width: 18, height: 18)
                .scaleEffect(pulse ? 1.4 : 0.6).opacity(pulse ? 0 : 1)
            Circle().fill(color).frame(width: 8, height: 8).shadow(color: color, radius: 4)
        }
        .frame(width: 18, height: 18)
        .onAppear {
            guard !ScreenshotMode.isOn else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

/// Big gradient call-to-action button.
struct PrimaryButton: View {
    let title: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(.headline, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(Theme.accent))
                .foregroundStyle(.white)
                .shadow(color: Theme.violet.opacity(0.5), radius: 16, y: 6)
        }
        .buttonStyle(PressStyle(glow: Theme.violet))
    }
}
