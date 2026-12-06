import SwiftUI

struct TouchpadTabView: View {
    @EnvironmentObject var model: AppModel
    /// Slider position 0…1, mapped exponentially to 0.5×…50× speed.
    @AppStorage("touchSensitivityLevel") private var level = 0.5

    private var sensitivity: Double { 0.5 * pow(100, level) }

    var body: some View {
        VStack(spacing: 14) {
            // Swipes are physical directions on the TV: never mirror them in right-to-left languages.
            TouchSurface(sensitivity: sensitivity)
                .environment(\.layoutDirection, .leftToRight)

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

            HStack(spacing: 10) {
                media(.rewind, "backward.fill")
                media(.playPause, "playpause.fill", glow: Neon.magenta)
                media(.fastForward, "forward.fill")
                media(.tvInput, "rectangle.portrait.and.arrow.right")
            }
            // Playback controls keep their order in every language (Apple HIG).
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func media(_ key: TVKey, _ icon: String, glow: Color = Neon.cyan) -> some View {
        Button { model.press(key) } label: { Image(systemName: icon) }
            .buttonStyle(GlassKeyStyle(glow: glow))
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
            .opacity(trail.isEmpty ? 1 : 0.2)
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
