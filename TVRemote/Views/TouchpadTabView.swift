import SwiftUI

struct TouchpadTabView: View {
    @EnvironmentObject var model: AppModel
    /// Slider position 0…1, mapped exponentially to 0.5×…50× speed.
    @AppStorage("touchSensitivityLevel") private var level = 0.5
    @Environment(\.largeLayout) private var large

    private var sensitivity: Double { 0.5 * pow(100, level) }

    var body: some View {
        VStack(spacing: 14) {
            TouchSurface(sensitivity: sensitivity)

            GlassCard {
                VStack(spacing: 8) {
                    HStack {
                        Image(systemName: "tortoise")
                            .foregroundStyle(Neon.muted)
                        Slider(value: $level, in: 0...1) { editing in
                            if !editing { Haptics.tap(enabled: model.hapticsOn) }
                        }
                        .tint(Neon.cyan)
                        Image(systemName: "hare")
                            .foregroundStyle(Neon.muted)
                    }
                    HStack {
                        Text(L("Чувствительность"))
                        Spacer()
                        Text(String(format: sensitivity < 10 ? "%.1f×" : "%.0f×", sensitivity))
                            .monospacedDigit()
                            .foregroundStyle(Neon.cyan)
                            .contentTransition(.numericText())
                            .animation(.snappy, value: sensitivity)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Neon.muted)
                }
            }

            // On a tall iPad the media keys sit under the remote instead.
            if !large {
                MediaKeys()
            }
        }
    }
}

/// Rewind, play/pause, fast forward and input.
struct MediaKeys: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.largeLayout) private var large

    var body: some View {
        HStack(spacing: large ? 14 : 10) {
            media(.rewind, "backward.fill")
            media(.playPause, "playpause.fill", glow: Neon.magenta)
            media(.fastForward, "forward.fill")
            media(.tvInput, "rectangle.portrait.and.arrow.right")
        }
    }

    private func media(_ key: TVKey, _ icon: String, glow: Color = Neon.cyan) -> some View {
        Button { model.press(key) } label: {
            Image(systemName: icon).font(.system(size: large ? 24 : 20, weight: .medium))
        }
        .buttonStyle(GlassKeyStyle(glow: glow, height: large ? 72 : 52))
    }
}

private struct TrailDot: Identifiable {
    let id = UUID()
    let point: CGPoint
}

/// Swipe to move, tap for OK, hold for a long press.
struct TouchSurface: View {
    @EnvironmentObject var model: AppModel
    let sensitivity: Double

    @State private var anchor: CGPoint?
    @State private var start: CGPoint?
    @State private var moved = false
    @State private var longActive = false
    @State private var longTask: DispatchWorkItem?
    @State private var trail: [TrailDot] = []
    @State private var hint: String?
    @State private var hintID = UUID()
    @State private var glow = false

    private var threshold: CGFloat { CGFloat(70 / sensitivity) }
    /// App Store screenshot of the touchpad: shows a swipe frozen on screen.
    private var demo: Bool { ScreenshotMode.scene == "touchpad" }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Neon.panel)
                .overlay(GridPattern().stroke(Color.white.opacity(0.04), lineWidth: 1).clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous)))
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(LinearGradient(colors: [Neon.cyan.opacity(glow ? 0.6 : 0.15), Neon.magenta.opacity(glow ? 0.6 : 0.15)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                )
                .shadow(color: Neon.cyan.opacity(glow ? 0.35 : 0), radius: 20)

            ForEach(trail) { dot in
                TrailView().position(dot.point)
            }

            if demo {
                SwipeDemo()
            }

            if let hint {
                Text(hint)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Neon.cyan)
                    .shadow(color: Neon.cyan, radius: 8)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.4)))
                    .id(hintID)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 14)
            }

            VStack(spacing: 6) {
                Image(systemName: "hand.point.up.left")
                    .font(.system(size: 26))
                Text(L("Свайп — стрелки · Тап — OK · Удержание — долгое OK"))
                    .font(.system(size: 12))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Neon.muted.opacity(0.8))
            .opacity(trail.isEmpty && !demo ? 1 : 0.2)
            .animation(.easeInOut(duration: 0.3), value: trail.isEmpty)
            .padding()
            .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged(changed)
                .onEnded(ended)
        )
        .frame(maxHeight: .infinity)
    }

    private func changed(_ value: DragGesture.Value) {
        let p = value.location
        if start == nil {
            start = p
            anchor = p
            moved = false
            withAnimation(.easeOut(duration: 0.2)) { glow = true }
            let task = DispatchWorkItem {
                guard !moved else { return }
                longActive = true
                model.longPress(.dpadCenter, began: true)
                show(L("● Долгое OK"))
            }
            longTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: task)
        }
        addTrail(p)
        guard let a = anchor else { return }
        let dx = p.x - a.x, dy = p.y - a.y
        if hypot(p.x - (start?.x ?? p.x), p.y - (start?.y ?? p.y)) > 10 { moved = true }
        if abs(dx) > threshold || abs(dy) > threshold {
            let key: TVKey
            let label: String
            let steps: Int
            var next = a
            if abs(dx) > abs(dy) {
                key = dx > 0 ? .dpadRight : .dpadLeft
                label = dx > 0 ? L("→ Вправо") : L("← Влево")
                steps = Int(abs(dx) / threshold)
                next.x += CGFloat(steps) * threshold * (dx > 0 ? 1 : -1)
                next.y = p.y
            } else {
                key = dy > 0 ? .dpadDown : .dpadUp
                label = dy > 0 ? L("↓ Вниз") : L("↑ Вверх")
                steps = Int(abs(dy) / threshold)
                next.y += CGFloat(steps) * threshold * (dy > 0 ? 1 : -1)
                next.x = p.x
            }
            // A fast swipe can cover several steps between two touch events.
            for i in 0..<min(steps, 25) {
                model.press(key, haptic: i == 0)
            }
            show(label)
            anchor = next
        }
    }

    private func ended(_ value: DragGesture.Value) {
        longTask?.cancel()
        if longActive {
            model.longPress(.dpadCenter, began: false)
        } else if !moved {
            model.press(.dpadCenter)
            show("● OK")
        }
        longActive = false
        start = nil
        anchor = nil
        withAnimation(.easeOut(duration: 0.4)) { glow = false }
    }

    private func addTrail(_ p: CGPoint) {
        if let last = trail.last, hypot(last.point.x - p.x, last.point.y - p.y) < 6 { return }
        let dot = TrailDot(point: p)
        trail.append(dot)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { trail.removeAll { $0.id == dot.id } }
    }

    private func show(_ text: String) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            hint = text
            hintID = UUID()
        }
        let id = hintID
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if hintID == id { withAnimation(.easeOut(duration: 0.25)) { hint = nil } }
        }
    }
}

private struct TrailView: View {
    @State private var fade = false
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [Neon.magenta, Neon.violet.opacity(0)], center: .center, startRadius: 0, endRadius: 24))
            .frame(width: 48, height: 48)
            .scaleEffect(fade ? 0.2 : 1)
            .opacity(fade ? 0 : 0.9)
            .allowsHitTesting(false)
            .onAppear { withAnimation(.easeOut(duration: 0.55)) { fade = true } }
    }
}

/// A swipe to the right drawn still, for the App Store screenshot of the touchpad.
private struct SwipeDemo: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let start = CGPoint(x: w * 0.2, y: h * 0.6)
            let end = CGPoint(x: w * 0.78, y: h * 0.47)
            ZStack {
                Path { p in
                    p.move(to: start)
                    p.addQuadCurve(to: end, control: CGPoint(x: w * 0.5, y: h * 0.43))
                }
                .stroke(LinearGradient(colors: [Neon.violet.opacity(0), Neon.violet, Neon.magenta],
                                       startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .shadow(color: Neon.magenta.opacity(0.8), radius: 14)

                Circle()
                    .fill(RadialGradient(colors: [.white, Neon.magenta, Neon.violet.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: 40))
                    .frame(width: 80, height: 80)
                    .position(end)

                Text(L("→ Вправо"))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Neon.cyan)
                    .shadow(color: Neon.cyan, radius: 8)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.4)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 14)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct GridPattern: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step: CGFloat = 28
        var x: CGFloat = 0
        while x < rect.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: rect.height)); x += step }
        var y: CGFloat = 0
        while y < rect.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: rect.width, y: y)); y += step }
        return path
    }
}
