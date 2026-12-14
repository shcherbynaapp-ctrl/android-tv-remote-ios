import SwiftUI

/// The "screen" above the remote: which TV, connection, volume level, what's playing,
/// and a flash of the last key pressed.
struct DisplayPanel: View {
    @EnvironmentObject var remote: RemoteModel
    var onFindTV: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.lcd)
            Scanlines().clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)).opacity(0.5)
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Theme.cyan.opacity(0.55), Theme.violet.opacity(0.35), .white.opacity(0.05)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
            content.padding(.horizontal, 18).padding(.vertical, 14)
            if let flash = remote.flash {
                Text(flash.text)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.cyan)
                    .shadow(color: Theme.cyan.opacity(0.9), radius: 12)
                    .padding(.horizontal, 18).padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: Capsule())
                    .id(flash.id)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(height: 158)
        .shadow(color: Theme.cyan.opacity(0.18), radius: 24, y: 8)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                StatusDot(status: remote.status)
                Text(remote.device?.name ?? L("No TV connected"))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let platform = remote.device?.platform { PlatformBadge(platform: platform) }
            }
            Spacer(minLength: 6)
            switch remote.status {
            case .connected: connectedView
            default: statusView
            }
        }
    }

    private var connectedView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline) {
                VolumeMeter(level: remote.volume, max: remote.maxVolume, muted: remote.muted, steps: remote.volumeSteps)
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(remote.muted ? L("Mute").uppercased() : "VOL")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(remote.muted ? Theme.red : Theme.cyan.opacity(0.8))
                    Group {
                        if let v = remote.volume {
                            Text(verbatim: "\(v)").contentTransition(.numericText(value: Double(v)))
                        } else {
                            Image(systemName: remote.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 24, weight: .bold))
                        }
                    }
                    .font(.system(size: 38, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .shadow(color: Theme.cyan.opacity(0.6), radius: 8)
                }
            }
            HStack(spacing: 6) {
                Image(systemName: remote.powerOn ? "play.tv.fill" : "moon.zzz.fill")
                    .foregroundStyle(Theme.violet)
                Text(remote.powerOn ? (remote.nowPlaying ?? L("Connected")) : L("Standby"))
                    .lineLimit(1)
                    .contentTransition(.opacity)
                Spacer()
                Text(Date(), style: .time).monospacedDigit().foregroundStyle(.white.opacity(0.55))
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.85))
        }
    }

    private var statusView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(statusTitle).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(.white)
                Text(statusDetail).font(.footnote).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
            }
            Spacer(minLength: 8)
            switch remote.status {
            case .failed:
                Button { remote.retry() } label: { pill(L("Retry"), "arrow.clockwise") }.buttonStyle(PressStyle())
            case .idle:
                Button(action: onFindTV) { pill(L("Find TV"), "dot.radiowaves.left.and.right") }.buttonStyle(PressStyle())
            default:
                ProgressView().tint(Theme.cyan).controlSize(.large)
            }
        }
    }

    private func pill(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Capsule().fill(Theme.accent))
            .foregroundStyle(.white)
    }

    private var statusTitle: String {
        switch remote.status {
        case .idle: return L("Let’s find your TV")
        case .connecting: return L("Connecting…")
        case .waitingForApproval: return L("Allow on your TV")
        case .needsCode: return L("Enter the code from your TV")
        case .failed: return L("Not connected")
        case .connected: return ""
        }
    }

    private var statusDetail: String {
        switch remote.status {
        case .idle: return L("Samsung, LG, Xiaomi, Sony, TCL, Roku and more")
        case .connecting: return remote.device?.platform.title ?? ""
        case .waitingForApproval: return L("Press Allow with your TV remote")
        case .needsCode: return L("Shown on your TV screen")
        case .failed(let message): return message
        case .connected: return ""
        }
    }
}

/// Segmented level meter. For TVs that don't report a level it shows a moving wave.
struct VolumeMeter: View {
    let level: Int?
    let max: Int
    let muted: Bool
    let steps: Int
    private let count = 20

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(color(i))
                    .frame(width: 7, height: 10 + CGFloat(i) * 1.6)
                    .shadow(color: lit(i) ? color(i).opacity(0.8) : .clear, radius: 4)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6).delay(Double(i) * 0.012), value: filled)
            }
        }
        .accessibilityLabel(level.map { LF("Volume %d", $0) } ?? L("Volume"))
    }

    private var filled: Int {
        if let level { return Int((Double(level) / Double(Swift.max(max, 1)) * Double(count)).rounded(.up)) }
        return ((steps % count) + count) % count + 1
    }

    private func lit(_ i: Int) -> Bool {
        guard !muted else { return false }
        if level == nil { return abs(i - (filled - 1)) <= 1 }
        return i < filled
    }

    private func color(_ i: Int) -> Color {
        guard lit(i) else { return .white.opacity(0.1) }
        let t = Double(i) / Double(count - 1)
        return t < 0.55 ? Theme.cyan : (t < 0.85 ? Theme.violet : Theme.pink)
    }
}

/// Faint horizontal lines for an LCD look.
struct Scanlines: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.025)))
                y += 3
            }
        }
        .allowsHitTesting(false)
    }
}
