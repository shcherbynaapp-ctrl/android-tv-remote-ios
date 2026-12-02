import SwiftUI

struct RemoteTabView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.compactLayout) private var compact
    @Environment(\.largeLayout) private var large

    var body: some View {
        if large {
            largeContent
        } else {
            ScrollView(showsIndicators: false) {
                content
            }
            .scrollDisabled(!compact)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// Tall iPad: bigger keys spread over the whole height, with the media keys at the bottom.
    private var largeContent: some View {
        VStack(spacing: 0) {
            DPadView()
                .padding(.top, 8)
            Spacer(minLength: 20)
            HStack(spacing: 14) {
                key(.back, "arrow.uturn.backward")
                key(.home, "house")
                key(.menu, "line.3.horizontal")
            }
            Spacer(minLength: 20)
            HStack(alignment: .center, spacing: 14) {
                Rocker(title: "VOL", up: .volumeUp, down: .volumeDown, upIcon: "plus", downIcon: "minus")
                VolumeMeter()
                Rocker(title: "CH", up: .channelUp, down: .channelDown, upIcon: "chevron.up", downIcon: "chevron.down")
            }
            .frame(height: 260)
            Spacer(minLength: 20)
            MediaKeys()
        }
        .padding(.bottom, 4)
    }

    private var content: some View {
        VStack(spacing: compact ? 12 : 18) {
            DPadView()
                .padding(.top, 4)

            HStack(spacing: 12) {
                key(.back, "arrow.uturn.backward")
                key(.home, "house")
                key(.menu, "line.3.horizontal")
            }

            HStack(alignment: .center, spacing: 12) {
                Rocker(title: "VOL", up: .volumeUp, down: .volumeDown, upIcon: "plus", downIcon: "minus")
                VolumeMeter()
                Rocker(title: "CH", up: .channelUp, down: .channelDown, upIcon: "chevron.up", downIcon: "chevron.down")
            }
            .frame(height: compact ? 112 : 132)
        }
    }

    private func key(_ k: TVKey, _ icon: String) -> some View {
        Button { model.press(k) } label: {
            Image(systemName: icon).font(.system(size: large ? 26 : 20, weight: .medium))
        }
        .buttonStyle(GlassKeyStyle(height: large ? 72 : 52))
    }
}

struct DPadView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.compactLayout) private var compact
    @Environment(\.largeLayout) private var large
    @State private var hue = 0.0
    @State private var ripples: [UUID] = []
    @State private var lit: TVKey?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                // Rotating neon ring
                Circle()
                    .strokeBorder(
                        AngularGradient(colors: [Neon.cyan, Neon.violet, Neon.magenta, Neon.cyan], center: .center),
                        lineWidth: 2
                    )
                    .rotationEffect(.degrees(hue))
                    .shadow(color: Neon.violet.opacity(0.6), radius: 18)
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.09, green: 0.1, blue: 0.17), Color(red: 0.035, green: 0.04, blue: 0.07)],
                                         center: .init(x: 0.5, y: 0.4), startRadius: 0, endRadius: size * 0.6))
                    .padding(2)
                    .overlay(Circle().stroke(Color.white.opacity(0.08)).padding(3))

                arrow(.dpadUp, "chevron.up").offset(y: -size * 0.34)
                arrow(.dpadDown, "chevron.down").offset(y: size * 0.34)
                arrow(.dpadLeft, "chevron.left").offset(x: -size * 0.34)
                arrow(.dpadRight, "chevron.right").offset(x: size * 0.34)

                ForEach(ripples, id: \.self) { id in
                    RippleView(diameter: size).id(id)
                }

                Button {
                    fire(.dpadCenter)
                } label: {
                    Text("OK")
                        .font(.system(size: large ? 32 : 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Neon.cyan)
                        .frame(width: size * 0.42, height: size * 0.42)
                        .background(
                            Circle().fill(RadialGradient(colors: [Color(red: 0.11, green: 0.14, blue: 0.25), Color(red: 0.04, green: 0.05, blue: 0.09)],
                                                         center: .init(x: 0.5, y: 0.35), startRadius: 0, endRadius: size * 0.25))
                        )
                        .overlay(Circle().stroke(Neon.cyan.opacity(0.4), lineWidth: 1))
                        .shadow(color: Neon.cyan.opacity(lit == .dpadCenter ? 0.9 : 0.35), radius: lit == .dpadCenter ? 26 : 12)
                }
                .buttonStyle(SpringPressStyle())
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: large ? 460 : (compact ? 220 : 290))
        .onAppear {
            guard !Motion.reduced else { return }
            withAnimation(.linear(duration: 12).repeatForever(autoreverses: false)) { hue = 360 }
        }
    }

    private func arrow(_ key: TVKey, _ icon: String) -> some View {
        Button { fire(key) } label: {
            Image(systemName: icon)
                .font(.system(size: large ? 32 : 24, weight: .bold))
                .foregroundStyle(lit == key ? Neon.cyan : Neon.ink.opacity(0.8))
                .shadow(color: lit == key ? Neon.cyan : .clear, radius: 8)
                .scaleEffect(lit == key ? 1.3 : 1)
                .frame(width: large ? 92 : (compact ? 56 : 70), height: large ? 92 : (compact ? 56 : 70))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(icon.replacingOccurrences(of: "chevron.", with: ""))
    }

    private func fire(_ key: TVKey) {
        model.press(key)
        let id = UUID()
        ripples.append(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { ripples.removeAll { $0 == id } }
        withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) { lit = key }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.easeOut(duration: 0.3)) { if lit == key { lit = nil } }
        }
    }
}

struct RippleView: View {
    let diameter: CGFloat
    @State private var grow = false

    var body: some View {
        Circle()
            .stroke(Neon.cyan, lineWidth: 2)
            .frame(width: grow ? diameter : 20, height: grow ? diameter : 20)
            .opacity(grow ? 0 : 0.9)
            .allowsHitTesting(false)
            .onAppear { withAnimation(.easeOut(duration: 0.6)) { grow = true } }
    }
}

struct SpringPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.45), value: configuration.isPressed)
    }
}

struct Rocker: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let up: TVKey
    let down: TVKey
    let upIcon: String
    let downIcon: String
    @Environment(\.largeLayout) private var large

    var body: some View {
        VStack(spacing: 0) {
            RepeatButton(icon: upIcon) { model.press(up) }
            Text(title)
                .font(.system(size: large ? 14 : 10, weight: .semibold))
                .foregroundStyle(Neon.muted)
            RepeatButton(icon: downIcon) { model.press(down) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Neon.panel))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Neon.line))
    }
}

/// A button that repeats its action while held (for volume and channels).
struct RepeatButton: View {
    let icon: String
    let action: () -> Void
    @Environment(\.largeLayout) private var large
    @State private var pressed = false
    @State private var timer: Timer?

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: large ? 28 : 20, weight: .semibold))
            .foregroundStyle(pressed ? Neon.cyan : Neon.ink)
            .shadow(color: pressed ? Neon.cyan : .clear, radius: 8)
            .scaleEffect(pressed ? 0.82 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { pressed = true }
                        action()
                        timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { _ in
                            timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { _ in action() }
                        }
                    }
                    .onEnded { _ in
                        timer?.invalidate()
                        timer = nil
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { pressed = false }
                    }
            )
    }
}

struct VolumeMeter: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.largeLayout) private var large

    var body: some View {
        VStack(spacing: 10) {
            Text(model.muted ? "—" : "\(model.volume)")
                .font(.system(size: large ? 44 : 30, weight: .semibold, design: .rounded))
                .foregroundStyle(Neon.ink)
                .contentTransition(.numericText())
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: [Neon.violet, Neon.cyan], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * fraction)
                        .shadow(color: Neon.cyan.opacity(0.8), radius: 6)
                }
            }
            .frame(height: large ? 8 : 6)
            Button { model.press(.mute) } label: {
                Image(systemName: model.muted ? "speaker.slash.fill" : "speaker.wave.2")
                    .font(.system(size: large ? 20 : 15, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(GlassKeyStyle(glow: Neon.magenta, cornerRadius: large ? 16 : 12, height: large ? 52 : 36))
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: 110)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Neon.panel))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Neon.line))
    }

    private var fraction: CGFloat {
        guard model.volumeMax > 0, !model.muted else { return 0 }
        return min(1, CGFloat(model.volume) / CGFloat(model.volumeMax))
    }
}
