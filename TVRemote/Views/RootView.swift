import SwiftUI
import StoreKit

enum RemoteTab: String, CaseIterable, Identifiable {
    case remote, touchpad, more
    var id: String { rawValue }

    var title: String {
        switch self {
        case .remote: return L("Пульт")
        case .touchpad: return L("Тачпад")
        case .more: return L("Ещё")
        }
    }

    var icon: String {
        switch self {
        case .remote: return "circle.circle"
        case .touchpad: return "hand.draw"
        case .more: return "square.grid.2x2"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @State private var tab: RemoteTab = RemoteTab(rawValue: ScreenshotMode.scene ?? UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .remote
    @State private var forward = true
    @AppStorage("onboardingDone") private var onboardingDone = false
    @AppStorage("settingsTipShown") private var settingsTipShown = false
    @AppStorage("accent") private var accent = Accent.cyan.rawValue
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("volumeButtons") private var volumeButtons = true
    @State private var showReview = false
    @State private var showSettingsTip = false
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            NeonBackground()
            GeometryReader { geo in
                let wide = geo.size.width >= 700
                let compact = geo.size.width < 360 || geo.size.height < 640
                // Tall iPad window (portrait iPad mini and larger): bigger controls that fill the height.
                let large = wide && geo.size.height >= 1050
                VStack(spacing: 16) {
                    HeaderView()
                    Group {
                        if wide {
                            // iPad and unfolded phones: remote on the left, touchpad or "More" on the right.
                            HStack(alignment: .top, spacing: large ? 32 : 28) {
                                RemoteTabView()
                                    .frame(maxWidth: large ? 460 : 420)
                                ZStack {
                                    if tab == .more {
                                        MoreTabView().transition(.tabSlide(forward))
                                    } else {
                                        TouchpadTabView().transition(.tabSlide(forward))
                                    }
                                }
                                .frame(maxWidth: large ? 600 : 520)
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            ZStack {
                                switch tab {
                                case .remote:
                                    RemoteTabView().transition(.tabSlide(forward))
                                case .touchpad:
                                    TouchpadTabView().transition(.tabSlide(forward))
                                case .more:
                                    MoreTabView().transition(.tabSlide(forward))
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .disabled(!model.isConnected)
                    .opacity(model.isConnected ? 1 : 0.35)
                    .blur(radius: model.isConnected ? 0 : 2)
                    .animation(.easeInOut(duration: 0.3), value: model.isConnected)
                    TabBar(selection: $tab, forward: $forward, tabs: wide ? [.touchpad, .more] : RemoteTab.allCases)
                        .frame(maxWidth: wide ? 420 : .infinity)
                }
                .frame(maxWidth: wide ? 1100 : .infinity)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, wide ? 32 : (compact ? 12 : 18))
                .padding(.top, 8)
                .padding(.bottom, 6)
                .environment(\.compactLayout, compact)
                .environment(\.largeLayout, large)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: wide)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: compact)
                .onAppear { if wide && tab == .remote { tab = .touchpad } }
                .onChange(of: wide) { isWide in if isWide && tab == .remote { tab = .touchpad } }
            }

            if showSettingsTip {
                SettingsTip {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { showSettingsTip = false }
                    settingsTipShown = true
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 66)
                .padding(.trailing, 58)
                .transition(.scale(scale: 0.6, anchor: .topTrailing).combined(with: .opacity))
                .zIndex(5)
            }

            if !model.isConnected {
                ConnectionOverlay()
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            if showReview {
                ReviewPromptView(
                    onRate: {
                        ReviewPolicy.finish()
                        AppAnalytics.log("review_prompt_rate")
                        withAnimation(.easeOut(duration: 0.25)) { showReview = false }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { requestReview() }
                    },
                    onLater: {
                        ReviewPolicy.postpone()
                        AppAnalytics.log("review_prompt_later")
                        withAnimation(.easeOut(duration: 0.25)) { showReview = false }
                    }
                )
                .transition(.opacity)
                .zIndex(9)
            }

            if !onboardingDone {
                OnboardingView {
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { onboardingDone = true }
                    if model.current == nil { model.showDevices = true }
                }
                .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 1.1).combined(with: .opacity)))
                .zIndex(10)
            }
        }
        .id(accent)
        .background {
            if volumeButtons { SystemVolumeHost().frame(width: 1, height: 1) }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: model.connection)
        .sheet(isPresented: $model.showSettings) {
            SettingsView()
                .environmentObject(model)
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
        }
        .onAppear {
            if ScreenshotMode.scene == "review" { showReview = true }
            UIApplication.shared.isIdleTimerDisabled = keepAwake
            updateVolumeButtons()
            scheduleSettingsTip()
        }
        .onChange(of: keepAwake) { UIApplication.shared.isIdleTimerDisabled = $0 }
        .onChange(of: volumeActive) { _ in updateVolumeButtons() }
        .onChange(of: onboardingDone) { _ in scheduleSettingsTip() }
        .onChange(of: model.showSettings) { open in
            if open, showSettingsTip {
                showSettingsTip = false
                settingsTipShown = true
            }
        }
        .sheet(isPresented: Binding(get: { model.showDevices && onboardingDone },
                                    set: { model.showDevices = $0 })) {
            DevicesView().environmentObject(model)
        }
        .fullScreenCover(isPresented: $model.showPairing) {
            PairingView().environmentObject(model)
        }
        .onAppear { model.reconnectIfNeeded() }
        .onChange(of: model.sessionPresses) { presses in
            // Ask for a rating once the remote has really been used in this session.
            guard presses == ReviewPolicy.pressesBeforePrompt, onboardingDone, !showReview,
                  !ScreenshotMode.isOn, ReviewPolicy.shouldPrompt else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard model.isConnected, !model.showDevices, !model.showPairing, !model.showSettings else { return }
                ReviewPolicy.markShown()
                AppAnalytics.log("review_prompt_shown")
                withAnimation { showReview = true }
            }
        }
    }

    private var volumeActive: Bool {
        volumeButtons && model.isConnected && scenePhase == .active && !ScreenshotMode.isOn
    }

    private func updateVolumeButtons() {
        let hardware = HardwareVolume.shared
        hardware.onUp = { [weak m = model] in m?.press(.volumeUp) }
        hardware.onDown = { [weak m = model] in m?.press(.volumeDown) }
        if volumeActive {
            // Give the hidden volume view a moment to appear first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if volumeActive { hardware.start() }
            }
        } else {
            hardware.stop()
        }
    }

    private func scheduleSettingsTip() {
        guard onboardingDone, !settingsTipShown, !ScreenshotMode.isOn else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            guard onboardingDone, !settingsTipShown, !model.showSettings else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { showSettingsTip = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                guard showSettingsTip else { return }
                withAnimation(.easeOut(duration: 0.3)) { showSettingsTip = false }
                settingsTipShown = true
            }
        }
    }
}

struct HeaderView: View {
    @EnvironmentObject var model: AppModel
    @State private var gearTurn = 0.0

    var body: some View {
        HStack(spacing: 12) {
            Button {
                model.showDevices = true
            } label: {
                HStack(spacing: 10) {
                    PulseDot(color: statusColor)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(model.current?.name ?? L("Выберите ТВ"))
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .foregroundStyle(Neon.ink)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Neon.muted)
                        }
                        Text(statusText)
                            .font(.system(size: 12))
                            .foregroundStyle(Neon.muted)
                            .contentTransition(.opacity)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                Haptics.tap(enabled: model.hapticsOn)
                withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { gearTurn += 120 }
                model.showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .rotationEffect(.degrees(gearTurn))
            }
            .buttonStyle(GlassKeyStyle(cornerRadius: 24, height: 48))
            .frame(width: 48)
            .foregroundStyle(Neon.cyan)
            .accessibilityLabel(L("Настройки"))
            Button {
                model.press(.power)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 18, weight: .bold))
            }
            .buttonStyle(GlassKeyStyle(glow: Neon.magenta, cornerRadius: 24, height: 48))
            .frame(width: 48)
            .foregroundStyle(Neon.magenta)
            .shadow(color: Neon.magenta.opacity(model.isOn ? 0.5 : 0.1), radius: 12)
            .disabled(!model.isConnected)
            .accessibilityLabel(L("Питание"))
        }
    }

    private var statusColor: Color {
        switch model.connection {
        case .connected: return model.isOn ? Neon.cyan : Neon.violet
        case .connecting, .pairing: return Neon.violet
        case .failed, .idle: return Neon.magenta
        }
    }

    private var statusText: String {
        switch model.connection {
        case .connected: return model.isOn ? L("Подключено") : L("Подключено · экран выключен")
        case .connecting: return L("Подключение…")
        case .pairing: return L("Сопряжение…")
        case .failed: return L("Нет связи")
        case .idle: return L("Не подключено")
        }
    }
}

struct ConnectionOverlay: View {
    @EnvironmentObject var model: AppModel
    @State private var spin = false

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(AngularGradient(colors: [Neon.cyan, Neon.violet, Neon.magenta, Neon.cyan], center: .center),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 66, height: 66)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .opacity(isBusy ? 1 : 0)
                Image(systemName: isBusy ? "tv" : "wifi.exclamationmark")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(Neon.cyan)
                    .shadow(color: Neon.cyan, radius: 8)
            }
            .onAppear {
                withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = true }
            }
            Text(title)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Neon.ink)
            Text(subtitle)
                .font(.system(size: 15))
                .foregroundStyle(Neon.muted)
                .multilineTextAlignment(.center)
            if !isBusy {
                HStack(spacing: 10) {
                    Button(L("Повторить")) { model.connect() }
                        .buttonStyle(GlassKeyStyle(height: 46))
                    Button(L("Выбрать ТВ")) { model.showDevices = true }
                        .buttonStyle(GlassKeyStyle(glow: Neon.magenta, height: 46))
                }
                .font(.system(size: 16, weight: .semibold))
                if model.current != nil {
                    Button(L("Сопрячь заново")) { model.startPairing() }
                        .font(.system(size: 14))
                        .foregroundStyle(Neon.cyan)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Neon.panel))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Neon.cyan.opacity(0.3)))
        .shadow(color: Neon.cyan.opacity(0.25), radius: 30)
    }

    private var isBusy: Bool {
        model.connection == .connecting || model.connection == .pairing
    }

    private var title: String {
        switch model.connection {
        case .connecting, .pairing: return L("Подключаюсь")
        case .failed: return L("Нет связи с ТВ")
        default: return model.current == nil ? L("Телевизор не выбран") : L("Не подключено")
        }
    }

    private var subtitle: String {
        switch model.connection {
        case .connecting, .pairing: return model.current?.name ?? ""
        case .failed(let message): return message
        default: return L("Телефон и телевизор должны быть в одной Wi-Fi сети")
        }
    }
}

struct TabBar: View {
    @Binding var selection: RemoteTab
    @Binding var forward: Bool
    var tabs: [RemoteTab] = RemoteTab.allCases
    @Environment(\.compactLayout) private var compact
    @EnvironmentObject var model: AppModel
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 6) {
            ForEach(tabs) { item in
                Button {
                    guard item != selection else { return }
                    Haptics.tap(enabled: model.hapticsOn)
                    let all = RemoteTab.allCases
                    forward = all.firstIndex(of: item)! > all.firstIndex(of: selection)!
                    // Change the tab in the next pass so the old screen leaves in the new direction.
                    DispatchQueue.main.async {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { selection = item }
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 19, weight: .medium))
                            .symbolEffect(.bounce, value: selection == item)
                        if !compact {
                            Text(item.title).font(.system(size: 11, weight: .medium))
                        }
                    }
                    .foregroundStyle(selection == item ? Neon.cyan : Neon.muted)
                    .shadow(color: selection == item ? Neon.cyan.opacity(0.8) : .clear, radius: 6)
                    .frame(maxWidth: .infinity, minHeight: compact ? 44 : 50)
                    .accessibilityLabel(item.title)
                    .background {
                        if selection == item {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Neon.cyan.opacity(0.1))
                                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Neon.cyan.opacity(0.35)))
                                .matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Neon.panel))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Neon.line))
    }
}

/// Tabs slide a little in the direction of travel and fade.
private struct SlideFade: ViewModifier {
    let x: CGFloat
    let opacity: Double
    let scale: CGFloat

    func body(content: Content) -> some View {
        content.offset(x: x).opacity(opacity).scaleEffect(scale)
    }
}

extension AnyTransition {
    static func tabSlide(_ forward: Bool) -> AnyTransition {
        let distance: CGFloat = Motion.reduced ? 0 : 48
        return .asymmetric(
            insertion: .modifier(active: SlideFade(x: forward ? distance : -distance, opacity: 0, scale: 0.97),
                                 identity: SlideFade(x: 0, opacity: 1, scale: 1)),
            removal: .modifier(active: SlideFade(x: forward ? -distance : distance, opacity: 0, scale: 0.97),
                               identity: SlideFade(x: 0, opacity: 1, scale: 1))
        )
    }
}

/// One-time hint that points at the settings button.
struct SettingsTip: View {
    let onClose: () -> Void
    @State private var bob = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Triangle()
                .fill(Neon.cyan)
                .frame(width: 18, height: 10)
                .padding(.trailing, 35)
            HStack(spacing: 10) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16, weight: .semibold))
                Text(L("Здесь настройки и повтор обучения"))
                    .font(.system(size: 14, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                }
                .accessibilityLabel(L("Закрыть"))
            }
            .foregroundStyle(Neon.base)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: 250)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Neon.cyan))
            .shadow(color: Neon.cyan.opacity(0.6), radius: 16)
        }
        .offset(y: bob ? 4 : 0)
        .onAppear {
            guard !Motion.reduced else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { bob = true }
        }
        .onTapGesture(perform: onClose)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
