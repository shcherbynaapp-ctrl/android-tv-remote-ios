import SwiftUI

/// Round D-pad: tap an arrow or swipe anywhere on the ring. The pressed side lights up.
struct DPad: View {
    @EnvironmentObject var remote: RemoteModel
    var size: CGFloat = 200
    @State private var lit: RemoteKey?
    @State private var ripple = false

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Color.white.opacity(0.12), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(Theme.stroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
            // Lit quarter of the ring.
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(AngularGradient(colors: [Theme.cyan.opacity(0), Theme.cyan, Theme.violet.opacity(0)], center: .center),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(angle(lit) - 45))
                .padding(5)
                .opacity(lit == nil || lit == .ok ? 0 : 1)
                .shadow(color: Theme.cyan, radius: 8)
            arrow(.up, "chevron.up").offset(y: -size * 0.34)
            arrow(.down, "chevron.down").offset(y: size * 0.34)
            arrow(.left, "chevron.left").offset(x: -size * 0.34)
            arrow(.right, "chevron.right").offset(x: size * 0.34)
            Button { tap(.ok) } label: {
                ZStack {
                    Circle().fill(Theme.accent).opacity(lit == .ok ? 1 : 0.85)
                    Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)
                    Circle().stroke(Theme.cyan, lineWidth: 2).scaleEffect(ripple ? 1.6 : 1).opacity(ripple ? 0 : 0.8)
                    Text("OK").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                }
                .frame(width: size * 0.40, height: size * 0.40)
                .shadow(color: Theme.violet.opacity(0.55), radius: 14, y: 4)
            }
            .buttonStyle(PressStyle(glow: Theme.violet))
            .accessibilityLabel(Text("OK"))
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { v in
            let dx = v.translation.width, dy = v.translation.height
            tap(abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up))
        })
    }

    private func arrow(_ key: RemoteKey, _ symbol: String) -> some View {
        Button { tap(key) } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(lit == key ? Theme.cyan : .white.opacity(0.85))
                .frame(width: size * 0.3, height: size * 0.3)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(accessibility(key)))
    }

    private func accessibility(_ key: RemoteKey) -> String {
        switch key {
        case .up: return L("Up")
        case .down: return L("Down")
        case .left: return L("Left")
        default: return L("Right")
        }
    }

    private func angle(_ key: RemoteKey?) -> Double {
        switch key {
        case .right: return 0
        case .down: return 90
        case .left: return 180
        default: return 270
        }
    }

    private func tap(_ key: RemoteKey) {
        remote.press(key)
        withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) { lit = key }
        if key == .ok {
            ripple = false
            withAnimation(.easeOut(duration: 0.5)) { ripple = true }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if lit == key { withAnimation(.easeOut(duration: 0.3)) { lit = nil } }
        }
    }
}

/// Touchpad: swipe to move, tap to select. A glowing dot follows the finger.
struct Touchpad: View {
    @EnvironmentObject var remote: RemoteModel
    @State private var touch: CGPoint?
    @State private var trail: [CGPoint] = []
    @State private var start: CGPoint?
    @State private var tapPulse = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.stroke))
                VStack(spacing: 6) {
                    Image(systemName: "hand.draw").font(.system(size: 26))
                    Text("Swipe to move, tap to select").font(.footnote)
                }
                .foregroundStyle(.white.opacity(touch == nil ? 0.35 : 0.12))
                ForEach(Array(trail.enumerated()), id: \.offset) { i, p in
                    Circle().fill(Theme.cyan.opacity(Double(i + 1) / Double(trail.count + 1) * 0.5))
                        .frame(width: 10 + CGFloat(i) * 1.5).position(p)
                }
                if let touch {
                    Circle().fill(Theme.cyan).frame(width: 26).blur(radius: 1).shadow(color: Theme.cyan, radius: 12).position(touch)
                }
                Circle().stroke(Theme.violet, lineWidth: 3).frame(width: 60)
                    .scaleEffect(tapPulse ? 2.2 : 0.5).opacity(tapPulse ? 0 : (touch == nil ? 0 : 0.9))
                    .position(touch ?? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if start == nil { start = v.location }
                    touch = v.location
                    trail.append(v.location)
                    if trail.count > 12 { trail.removeFirst() }
                    // Long swipes repeat: every 60 pt is one more step.
                    if let s = start {
                        let dx = v.location.x - s.x, dy = v.location.y - s.y
                        if max(abs(dx), abs(dy)) > 60 {
                            remote.press(abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up))
                            start = v.location
                        }
                    }
                }
                .onEnded { v in
                    if v.translation.width.magnitude < 10 && v.translation.height.magnitude < 10 {
                        remote.press(.ok)
                        tapPulse = false
                        withAnimation(.easeOut(duration: 0.45)) { tapPulse = true }
                    }
                    start = nil
                    withAnimation(.easeOut(duration: 0.35)) { touch = nil; trail = [] }
                })
        }
    }
}

/// Vertical rocker: + on top, − below, a label in the middle.
struct Rocker: View {
    @EnvironmentObject var remote: RemoteModel
    let title: String
    let up: RemoteKey
    let down: RemoteKey
    var upSymbol = "plus"
    var downSymbol = "minus"

    var body: some View {
        VStack(spacing: 0) {
            half(up, upSymbol)
            Text(title).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                .padding(.vertical, 2)
            half(down, downSymbol)
        }
        .frame(width: 58)
        .background(Capsule().fill(LinearGradient(colors: [Color.white.opacity(0.12), Color.white.opacity(0.04)],
                                                  startPoint: .top, endPoint: .bottom)))
        .overlay(Capsule().strokeBorder(Theme.stroke))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
    }

    private func half(_ key: RemoteKey, _ symbol: String) -> some View {
        Button { remote.press(key) } label: {
            Image(systemName: symbol).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                .frame(width: 58, height: 76).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(verbatim: "\(title) \(symbol == "plus" || symbol == "chevron.up" ? "+" : "−")"))
    }
}

/// Quick launch chips for streaming apps.
struct AppsRow: View {
    @EnvironmentObject var remote: RemoteModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(StreamingApp.allCases) { app in
                    Button { remote.launch(app) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: app.symbol)
                            Text(app.title).lineLimit(1)
                        }
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .padding(.horizontal, 14).frame(height: 40)
                        .background(Capsule().fill(color(app).opacity(0.22)))
                        .overlay(Capsule().strokeBorder(color(app).opacity(0.55)))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(PressStyle(glow: color(app)))
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func color(_ app: StreamingApp) -> Color {
        switch app {
        case .netflix: return Theme.red
        case .youtube: return Color(red: 1, green: 0.2, blue: 0.2)
        case .prime: return Theme.cyan
        case .disney: return Color(red: 0.3, green: 0.45, blue: 1)
        }
    }
}
