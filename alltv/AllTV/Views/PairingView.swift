import SwiftUI

/// Shown while the TV asks for approval or a code.
struct PairingView: View {
    @EnvironmentObject var remote: RemoteModel
    @State private var code = ""
    @State private var shake = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Spacer()
                Button { remote.disconnect() } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).padding(10)
                        .background(Circle().fill(Theme.surface))
                }
                .accessibilityLabel(Text("Cancel"))
            }
            switch remote.status {
            case .waitingForApproval: approval
            case .needsCode(let kind, let wrong): codeEntry(kind, wrong: wrong)
            default: ProgressView().controlSize(.large).tint(Theme.cyan)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(AppBackground())
        .preferredColorScheme(.dark)
        .tint(Theme.cyan)
        .onChange(of: remote.status) { _, s in
            if case .needsCode(_, true) = s {
                code = ""
                withAnimation(.default) { shake += 1 }
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }

    private var approval: some View {
        VStack(spacing: 18) {
            TVAllowIllustration().frame(height: 130)
            Text("Allow on your TV").font(.system(.title2, design: .rounded).weight(.bold))
            Text("A request appeared on your TV. Choose Allow (or Accept) with the TV’s own remote.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func codeEntry(_ kind: CodeKind, wrong: Bool) -> some View {
        let length = kind == .hex6 ? 6 : (kind == .pin4 ? 4 : 0)
        VStack(spacing: 16) {
            Image(systemName: kind == .psk ? "key.fill" : "lock.tv.fill")
                .font(.system(size: 42)).foregroundStyle(Theme.accent)
                .symbolEffect(.pulse, options: .repeating)
            Text(kind == .psk ? L("Enter the Pre-Shared Key") : L("Enter the code from your TV"))
                .font(.system(.title3, design: .rounded).weight(.bold))
            Text(kind == .psk
                 ? L("On the TV: Settings → Network → Home network → IP control. Set Authentication to “Normal and Pre-Shared Key” and choose a key, for example 0000.")
                 : L("Look at your TV screen and type the code you see."))
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
            ZStack {
                TextField("", text: $code)
                    .focused($focused)
                    .keyboardType(kind == .hex6 ? .asciiCapable : (kind == .pin4 ? .numberPad : .default))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .textContentType(.oneTimeCode)
                    .opacity(length == 0 ? 1 : 0.02)
                    .padding(.horizontal, 16).frame(height: 54)
                    .background(length == 0 ? RoundedRectangle(cornerRadius: 14).fill(Theme.surface) : nil)
                    .onChange(of: code) { _, new in
                        let cleaned = String(new.uppercased().filter { kind == .hex6 ? $0.isHexDigit : (kind == .pin4 ? $0.isNumber : true) })
                        let cut = length > 0 ? String(cleaned.prefix(length)) : cleaned
                        if cut != code { code = cut }
                        if length > 0 && cut.count == length { remote.submitCode(cut) }
                    }
                if length > 0 {
                    HStack(spacing: 8) {
                        ForEach(0..<length, id: \.self) { i in
                            let ch = i < code.count ? String(Array(code)[i]) : ""
                            Text(ch)
                                .font(.system(size: 26, weight: .bold, design: .monospaced))
                                .frame(width: 44, height: 56)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(i == code.count ? Theme.cyan : Theme.stroke, lineWidth: i == code.count ? 2 : 1))
                                .scaleEffect(ch.isEmpty ? 1 : 1.05)
                                .animation(.spring(response: 0.25, dampingFraction: 0.5), value: ch)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .modifier(Shake(animatableData: CGFloat(shake)))
            .onTapGesture { focused = true }
            if wrong {
                Text(kind == .psk ? L("The TV didn’t accept this key.") : L("Wrong code, try again."))
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.red)
            }
            if kind == .psk {
                PrimaryButton(title: "Connect") { remote.submitCode(code) }.disabled(code.isEmpty)
            }
        }
        .onAppear { focused = true }
    }
}

struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 4), y: 0))
    }
}

/// A TV with a blinking "Allow?" dialog.
struct TVAllowIllustration: View {
    @State private var on = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(Color.black)
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.25), lineWidth: 3))
                .frame(width: 200, height: 118)
            VStack(spacing: 8) {
                Capsule().fill(.white.opacity(0.5)).frame(width: 90, height: 6)
                HStack(spacing: 8) {
                    Text("Allow").font(.system(size: 12, weight: .bold)).padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.cyan)).foregroundStyle(.black)
                        .scaleEffect(on ? 1.12 : 1)
                    Capsule().fill(.white.opacity(0.2)).frame(width: 50, height: 20)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.15)))
            .shadow(color: Theme.cyan.opacity(on ? 0.7 : 0.2), radius: 14)
        }
        .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { on = true } }
    }
}
