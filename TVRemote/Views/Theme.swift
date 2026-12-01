import SwiftUI

enum Neon {
    static let cyan = Color(red: 0.18, green: 0.95, blue: 1.0)
    static let magenta = Color(red: 1.0, green: 0.24, blue: 0.85)
    static let violet = Color(red: 0.54, green: 0.36, blue: 1.0)
    static let ink = Color(red: 0.93, green: 0.95, blue: 1.0)
    static let muted = Color(red: 0.54, green: 0.58, blue: 0.68)
    static let base = Color(red: 0.02, green: 0.024, blue: 0.043)
    static let glass = Color.white.opacity(0.055)
    static let line = Color.white.opacity(0.09)
}

/// Deep night background with two slowly drifting neon glows.
struct NeonBackground: View {
    @State private var drift = false

    var body: some View {
        ZStack {
            Neon.base
            Circle()
                .fill(Neon.violet.opacity(0.35))
                .frame(width: 420, height: 420)
                .blur(radius: 120)
                .offset(x: drift ? -120 : -60, y: drift ? -320 : -260)
            Circle()
                .fill(Neon.cyan.opacity(0.22))
                .frame(width: 360, height: 360)
                .blur(radius: 120)
                .offset(x: drift ? 150 : 90, y: drift ? 260 : 320)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

/// Glass key with a springy press and neon glow.
struct GlassKeyStyle: ButtonStyle {
    var glow: Color = Neon.cyan
    var cornerRadius: CGFloat = 18
    var height: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(pressed ? glow : Neon.ink)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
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
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Neon.glass))
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Neon.line))
    }
}
