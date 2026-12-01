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
    @State private var tab: RemoteTab = RemoteTab(rawValue: ScreenshotMode.scene ?? "") ?? .remote
    @AppStorage("onboardingDone") private var onboardingDone = false
    @State private var showReview = false
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        ZStack {
            NeonBackground()
            VStack(spacing: 16) {
                HeaderView()
                ZStack {
                    switch tab {
                    case .remote:
                        RemoteTabView().transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .opacity))
                    case .touchpad:
                        TouchpadTabView().transition(.scale(scale: 0.94).combined(with: .opacity))
                    case .more:
                        MoreTabView().transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .disabled(!model.isConnected)
                .opacity(model.isConnected ? 1 : 0.35)
                .blur(radius: model.isConnected ? 0 : 2)
                .animation(.easeInOut(duration: 0.3), value: model.isConnected)
                TabBar(selection: $tab)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 6)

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
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: model.connection)
        .sheet(isPresented: Binding(get: { model.showDevices && onboardingDone },
                                    set: { model.showDevices = $0 })) {
            DevicesView().environmentObject(model)
        }
        .fullScreenCover(isPresented: $model.showPairing) {
            PairingView().environmentObject(model)
        }
        .onAppear { model.reconnectIfNeeded() }
        .onChange(of: model.connection) { state in
            // Ask for a rating once the remote is actually working on the 2nd launch.
            guard state == .connected, onboardingDone, !showReview, !ScreenshotMode.isOn, ReviewPolicy.shouldPrompt else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                guard model.isConnected, !model.showDevices, !model.showPairing else { return }
                AppAnalytics.log("review_prompt_shown")
                withAnimation { showReview = true }
            }
        }
    }
}

struct HeaderView: View {
    @EnvironmentObject var model: AppModel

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
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(.ultraThinMaterial))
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
    @EnvironmentObject var model: AppModel
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 6) {
            ForEach(RemoteTab.allCases) { item in
                Button {
                    Haptics.tap(enabled: model.hapticsOn)
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) { selection = item }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon).font(.system(size: 19, weight: .medium))
                        Text(item.title).font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(selection == item ? Neon.cyan : Neon.muted)
                    .shadow(color: selection == item ? Neon.cyan.opacity(0.8) : .clear, radius: 6)
                    .frame(maxWidth: .infinity, minHeight: 50)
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
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Neon.line))
    }
}
