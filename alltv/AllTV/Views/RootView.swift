import StoreKit
import SwiftUI

struct RootView: View {
    @EnvironmentObject var remote: RemoteModel
    @Environment(\.scenePhase) private var phase
    @Environment(\.requestReview) private var requestReview
    @AppStorage("onboarded") private var onboarded = false
    @AppStorage("padMode") private var touchpad = false
    @State private var showDevices = false
    @State private var showSettings = false
    @State private var showKeyboard = false
    @State private var showNumbers = false
    @State private var showReview = false
    @StateObject private var appStore = AppStoreInfo()

    var body: some View {
        ZStack {
            AppBackground()
            if onboarded || ScreenshotMode.scene.map({ $0 != "onboarding" && $0 != "brands" }) == true {
                remoteScreen.transition(.opacity.combined(with: .scale(scale: 1.04)))
            } else {
                OnboardingView {
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { onboarded = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showDevices = true }
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showDevices) { DevicesView().environmentObject(remote) }
        .sheet(isPresented: $showSettings) { SettingsView(appStore: appStore).environmentObject(remote) }
        .sheet(isPresented: $showKeyboard) {
            KeyboardSheet().environmentObject(remote).presentationDetents([.height(260)])
        }
        .sheet(isPresented: $showNumbers) {
            NumberPadSheet().environmentObject(remote).presentationDetents([.height(470)])
        }
        .sheet(isPresented: pairingShown) {
            PairingView().environmentObject(remote).presentationDetents([.medium]).interactiveDismissDisabled()
        }
        .sheet(isPresented: $showReview) {
            ReviewPromptView(onRate: {
                ReviewPolicy.rated()
                requestReview()
                showReview = false
            }, onLater: {
                ReviewPolicy.postpone()
                showReview = false
            })
            .presentationDetents([.medium])
        }
        .alert(Text("Update available"), isPresented: Binding(
            get: { appStore.updateVersion != nil && !showReview },
            set: { if !$0 { appStore.updateVersion = nil } })) {
            Button("Update") {
                if let url = appStore.pageURL { UIApplication.shared.open(url) }
                appStore.updateVersion = nil
            }
            Button("Later", role: .cancel) { appStore.snoozeUpdate() }
        } message: {
            Text("A new version of the app is ready in the App Store. Update to get the latest improvements.")
        }
        .onAppear(perform: startUp)
        .onChange(of: phase) { _, p in
            if p == .active {
                if onboarded && !remote.isConnected { remote.reconnectLast() }
                Task { await appStore.refresh() }
            }
        }
        .onChange(of: remote.flash) { _, _ in
            if ReviewPolicy.shouldPrompt && !showReview && remote.isConnected {
                ReviewPolicy.markShown()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { showReview = true }
            }
        }
    }

    private var pairingShown: Binding<Bool> {
        Binding(get: {
            switch remote.status {
            case .waitingForApproval, .needsCode: return !showDevices
            default: return false
            }
        }, set: { if !$0 && !remote.isConnected { remote.disconnect() } })
    }

    private func startUp() {
        switch ScreenshotMode.scene {
        case "devices": showDevices = true
        case "keyboard": touchpad = true; showKeyboard = true
        default: break
        }
        if ScreenshotMode.isOn && ScreenshotMode.scene != "keyboard" { touchpad = false }
        if onboarded { remote.reconnectLast() }
    }

    private var remoteScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                topBar
                DisplayPanel(onFindTV: { showDevices = true })
                    .onTapGesture { if !remote.isConnected { showDevices = true } }
                toolsRow
                ZStack {
                    if touchpad {
                        HStack(spacing: 12) {
                            Rocker(title: "VOL", up: .volumeUp, down: .volumeDown)
                            Touchpad().frame(height: 200)
                            Rocker(title: "CH", up: .channelUp, down: .channelDown, upSymbol: "chevron.up", downSymbol: "chevron.down")
                        }
                        .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
                    } else {
                        HStack(spacing: 12) {
                            Rocker(title: "VOL", up: .volumeUp, down: .volumeDown)
                            Spacer(minLength: 0)
                            DPad(size: 196)
                            Spacer(minLength: 0)
                            Rocker(title: "CH", up: .channelUp, down: .channelDown, upSymbol: "chevron.up", downSymbol: "chevron.down")
                        }
                        .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
                    }
                }
                .frame(height: 210)
                HStack {
                    RemoteKeyButton(key: .back, symbol: "arrow.uturn.backward", label: "Back")
                    Spacer()
                    RemoteKeyButton(key: .home, symbol: "house.fill", size: 64, label: "Home")
                    Spacer()
                    RemoteKeyButton(key: .menu, symbol: "line.3.horizontal", label: "Menu")
                }
                .padding(.horizontal, 26)
                mediaRow
                if remote.device?.platform.supportsApps ?? true {
                    AppsRow().padding(.horizontal, -20)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            RemoteKeyButton(key: .power, symbol: "power", size: 48, tint: Theme.red, label: "Power")
            Spacer()
            Button { showDevices = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "tv").font(.system(size: 15, weight: .bold))
                    Text(remote.device == nil ? L("Choose TV") : L("Switch TV")).font(.system(.subheadline, design: .rounded).weight(.bold))
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .heavy))
                }
                .padding(.horizontal, 14).frame(height: 40)
                .background(Capsule().fill(Theme.surface))
                .overlay(Capsule().strokeBorder(Theme.stroke))
                .foregroundStyle(.white)
            }
            .buttonStyle(PressStyle())
            Spacer()
            Button { showSettings = true } label: {
                KeyFace(size: 48) { Image(systemName: "gearshape.fill").font(.system(size: 18, weight: .semibold)) }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Text("Settings"))
        }
    }

    private var toolsRow: some View {
        HStack {
            RemoteKeyButton(key: .input, symbol: "rectangle.on.rectangle", size: 50, label: "Input")
            Spacer()
            RemoteKeyButton(key: .mute, symbol: remote.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", size: 50,
                            tint: remote.muted ? Theme.red.opacity(0.8) : nil, label: "Mute")
            Spacer()
            toolButton("number", "Numbers") { showNumbers = true }
            Spacer()
            toolButton("keyboard", "Keyboard") { showKeyboard = true }
                .opacity(remote.device?.platform.supportsText ?? true ? 1 : 0.35)
                .disabled(!(remote.device?.platform.supportsText ?? true))
            Spacer()
            toolButton(touchpad ? "circle.grid.cross.fill" : "hand.point.up.left.fill", touchpad ? "Buttons" : "Touchpad") {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { touchpad.toggle() }
            }
        }
    }

    private func toolButton(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button {
            if remote.haptics { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
            action()
        } label: {
            KeyFace(size: 50) { Image(systemName: symbol).font(.system(size: 18, weight: .semibold)) }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(label))
    }

    private var mediaRow: some View {
        HStack(spacing: 0) {
            ForEach([(RemoteKey.rewind, "backward.fill", LocalizedStringKey("Rewind")),
                     (.playPause, "playpause.fill", "Play / Pause"),
                     (.stop, "stop.fill", "Stop"),
                     (.fastForward, "forward.fill", "Fast forward")], id: \.1) { key, symbol, label in
                Button { remote.press(key) } label: {
                    Image(systemName: symbol).font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(Text(label))
            }
        }
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }
}

/// Digits and the TV-guide keys.
struct NumberPadSheet: View {
    @EnvironmentObject var remote: RemoteModel

    var body: some View {
        VStack(spacing: 16) {
            Capsule().fill(.white.opacity(0.2)).frame(width: 40, height: 5).padding(.top, 8)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 3), spacing: 14) {
                ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9], id: \.self) { digit($0) }
                RemoteKeyButton(key: .info, symbol: "info", size: 62, label: "Info")
                digit(0)
                RemoteKeyButton(key: .guide, symbol: "list.bullet.rectangle", size: 62, label: "Guide")
            }
            .padding(.horizontal, 36)
            HStack(spacing: 18) {
                RemoteKeyButton(key: .channelDown, symbol: "chevron.down", size: 52, label: "Channel down")
                RemoteKeyButton(key: .channelUp, symbol: "chevron.up", size: 52, label: "Channel up")
                RemoteKeyButton(key: .exit, symbol: "xmark", size: 52, label: "Exit")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(AppBackground())
        .preferredColorScheme(.dark)
    }

    private func digit(_ n: Int) -> some View {
        Button { remote.press(.digit(n)) } label: {
            KeyFace(size: 62) { Text(verbatim: "\(n)").font(.system(size: 26, weight: .bold, design: .rounded)) }
        }
        .buttonStyle(PressStyle())
    }
}

/// Types text into the TV's search or text field.
struct KeyboardSheet: View {
    @EnvironmentObject var remote: RemoteModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Type on your TV").font(.system(.title3, design: .rounded).weight(.bold))
            Text("Open a search or text field on the TV, then type here.").font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                TextField(L("Search or text"), text: $text)
                    .focused($focused)
                    .submitLabel(.send)
                    .onSubmit(send)
                    .padding(.horizontal, 16).frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.stroke))
                Button(action: send) {
                    KeyFace(size: 52, tint: Theme.violet) { Image(systemName: "paperplane.fill").font(.system(size: 18, weight: .bold)) }
                }
                .buttonStyle(PressStyle(glow: Theme.violet))
                .accessibilityLabel(Text("Send"))
            }
            HStack {
                Button { remote.press(.back) } label: { Label("Delete", systemImage: "delete.left") }
                Spacer()
                Button { remote.press(.ok) } label: { Label("Enter", systemImage: "return") }
            }
            .font(.subheadline.weight(.semibold))
            .tint(Theme.cyan)
        }
        .padding(24)
        .background(AppBackground())
        .preferredColorScheme(.dark)
        .onAppear { if !ScreenshotMode.isOn { focused = true } }
    }

    private func send() {
        guard !text.isEmpty else { return }
        remote.type(text)
        text = ""
    }
}
