import SwiftUI

/// Accent colour chosen in Settings. The whole UI is rebuilt when it changes.
enum Accent: String, CaseIterable, Identifiable {
    case cyan, mint, pink, gold
    var id: String { rawValue }

    static var current: Accent {
        Accent(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .cyan
    }

    var color: Color {
        switch self {
        case .cyan: return Color(red: 0.18, green: 0.95, blue: 1.0)
        case .mint: return Color(red: 0.25, green: 1.0, blue: 0.62)
        case .pink: return Color(red: 1.0, green: 0.45, blue: 0.78)
        case .gold: return Color(red: 1.0, green: 0.8, blue: 0.3)
        }
    }

    var title: String {
        switch self {
        case .cyan: return L("Циан")
        case .mint: return L("Мята")
        case .pink: return L("Розовый")
        case .gold: return L("Золото")
        }
    }
}

/// Reduced motion: the user's switch in Settings or the system accessibility setting.
enum Motion {
    static var reduced: Bool {
        UserDefaults.standard.bool(forKey: "reduceMotion") || UIAccessibility.isReduceMotionEnabled
    }
}

enum Neon {
    static var cyan: Color { Accent.current.color }
    /// Opaque-looking glass used instead of live blur, which is expensive with many keys.
    static let panel = Color(red: 0.075, green: 0.085, blue: 0.14).opacity(0.78)
    static let magenta = Color(red: 1.0, green: 0.24, blue: 0.85)
    static let violet = Color(red: 0.54, green: 0.36, blue: 1.0)
    static let ink = Color(red: 0.93, green: 0.95, blue: 1.0)
    static let muted = Color(red: 0.54, green: 0.58, blue: 0.68)
    static let base = Color(red: 0.02, green: 0.024, blue: 0.043)
    static let glass = Color.white.opacity(0.055)
    static let line = Color.white.opacity(0.09)
}

/// Deep night background with two slowly drifting neon glows.
/// Radial gradients instead of blurred circles keep it cheap to render.
struct NeonBackground: View {
    @State private var drift = false

    var body: some View {
        // The glows live in an overlay so their size never affects layout:
        // the background always takes exactly the screen size.
        Neon.base
            .overlay {
                ZStack {
                    glow(Neon.violet.opacity(0.42), size: 760)
                        .offset(x: drift ? -120 : -60, y: drift ? -320 : -260)
                    glow(Neon.cyan.opacity(0.24), size: 680)
                        .offset(x: drift ? 150 : 90, y: drift ? 260 : 320)
                }
            }
            .clipped()
            .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            guard !Motion.reduced else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }

    private func glow(_ color: Color, size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
    }
}

/// Glass key with a springy press and neon glow.
struct GlassKeyStyle: ButtonStyle {
    var glow: Color = Neon.cyan
    var cornerRadius: CGFloat = 18
    var height: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        GlassKey(configuration: configuration, glow: glow, cornerRadius: cornerRadius, height: height)
    }
}

private struct GlassKey: View {
    let configuration: ButtonStyleConfiguration
    let glow: Color
    let cornerRadius: CGFloat
    let height: CGFloat
    @Environment(\.compactLayout) private var compact

    var body: some View {
        let pressed = configuration.isPressed
        // Never below Apple's 44 pt minimum touch target.
        let height = compact ? max(44, self.height - 8) : self.height
        return configuration.label
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(pressed ? glow : Neon.ink)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Neon.panel)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(pressed ? glow.opacity(0.14) : Neon.glass)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(pressed ? glow : Neon.line, lineWidth: pressed ? 1.5 : 1)
            )
            .shadow(color: glow.opacity(pressed ? 0.7 : 0), radius: pressed ? 16 : 0)
            .scaleEffect(pressed ? 0.9 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.5), value: pressed)
    }
}

/// A pulsing status dot.
struct PulseDot: View {
    var color: Color
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 9, height: 9)
            .shadow(color: color, radius: 6)
            .scaleEffect(pulse ? 0.75 : 1)
            .opacity(pulse ? 0.45 : 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { pulse = true }
            }
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Neon.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Neon.panel)
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Neon.glass))
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Neon.line))
    }
}

/// True on small windows: the outer screen of a foldable phone, iPhone SE,
/// Slide Over on iPad. Views use it to tighten their layout.
private struct CompactLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var compactLayout: Bool {
        get { self[CompactLayoutKey.self] }
        set { self[CompactLayoutKey.self] = newValue }
    }
}

/// True on a tall iPad window, where the remote and the touchpad sit side by side
/// and the controls are made bigger to fill the screen.
private struct LargeLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var largeLayout: Bool {
        get { self[LargeLayoutKey.self] }
        set { self[LargeLayoutKey.self] = newValue }
    }
}
