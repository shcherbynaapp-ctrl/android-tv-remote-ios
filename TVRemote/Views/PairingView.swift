import SwiftUI

struct PairingView: View {
    @EnvironmentObject var model: AppModel
    @State private var code = ScreenshotMode.scene == "pairing" ? "4F9" : ""
    @State private var shake: CGFloat = 0
    @State private var successScale: CGFloat = 0.2

    private let keys = ["0","1","2","3","4","5","6","7","8","9","A","B","C","D","E","F"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    var body: some View {
        ZStack {
            NeonBackground()
            VStack(spacing: 18) {
                HStack {
                    Spacer()
                    Button { model.cancelPairing() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                    }
                    .buttonStyle(GlassKeyStyle(cornerRadius: 20, height: 40))
                    .frame(width: 40)
                }

                Text(L("Сопряжение"))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Neon.ink)
                Text(subtitle)
                    .font(.system(size: 15))
                    .foregroundStyle(statusIsError ? Neon.magenta : Neon.muted)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 40)
                    .contentTransition(.opacity)

                if model.pairingStatus == .paired {
                    success
                } else {
                    TVGlyph(waiting: model.pairingStatus == .connecting)
                        .frame(height: 120)

                    HStack(spacing: 8) {
                        ForEach(0..<6, id: \.self) { i in
                            CodeCell(char: char(at: i), active: i == code.count && canType)
                        }
                    }
                    .modifier(ShakeEffect(amount: shake))
                    // The code is Latin hex shown left to right on the TV: keep the cells in that order everywhere.
                    .environment(\.layoutDirection, .leftToRight)

                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(keys, id: \.self) { k in
                            Button { type(k) } label: {
                                Text(k).font(.system(size: 18, weight: .semibold, design: .rounded))
                            }
                            .buttonStyle(GlassKeyStyle(cornerRadius: 12, height: 46))
                        }
                        Button { if !code.isEmpty { code.removeLast() } } label: {
                            Image(systemName: "delete.backward")
                        }
                        .buttonStyle(GlassKeyStyle(glow: Neon.magenta, cornerRadius: 12, height: 46))
                        Button { code = "" } label: {
                            Image(systemName: "xmark.circle")
                        }
                        .buttonStyle(GlassKeyStyle(glow: Neon.magenta, cornerRadius: 12, height: 46))
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .disabled(!canType)
                    .opacity(canType ? 1 : 0.4)

                    if case .failed = model.pairingStatus {
                        Button(L("Попробовать снова")) {
                            code = ""
                            model.startPairing()
                        }
                        .font(.system(size: 17, weight: .semibold))
                        .buttonStyle(GlassKeyStyle(height: 52))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .preferredColorScheme(.dark)
        .onChange(of: model.wrongAttempts) { _ in
            withAnimation(.linear(duration: 0.45)) { shake += 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { code = "" }
        }
        .onChange(of: model.showPairing) { shown in if shown { code = "" } }
    }

    private var canType: Bool {
        model.pairingStatus == .waitingForCode || model.pairingStatus == .wrongCode
    }

    private var statusIsError: Bool {
        switch model.pairingStatus {
        case .failed, .wrongCode: return true
        default: return false
        }
    }

    private var subtitle: String {
        switch model.pairingStatus {
        case .connecting: return L("Связываюсь с телевизором…")
        case .waitingForCode: return L("Введите 6 символов, которые появились на экране телевизора")
        case .verifying: return L("Проверяю код…")
        case .wrongCode: return L("Код не подошёл. Проверьте символы и введите снова")
        case .paired: return L("Готово! Телефон запомнен телевизором")
        case .failed(let message): return message
        }
    }

    private func char(at i: Int) -> String {
        guard i < code.count else { return "" }
        return String(Array(code)[i])
    }

    private func type(_ k: String) {
        guard code.count < 6 else { return }
        Haptics.tap(enabled: model.hapticsOn)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { code.append(k) }
        if code.count == 6 { model.submitPairing(code: code) }
    }

    private var success: some View {
        ZStack {
            Circle()
                .stroke(AngularGradient(colors: [Neon.cyan, Neon.violet, Neon.magenta, Neon.cyan], center: .center), lineWidth: 4)
                .frame(width: 150, height: 150)
                .shadow(color: Neon.cyan, radius: 20)
            Image(systemName: "checkmark")
                .font(.system(size: 64, weight: .bold))
                .foregroundStyle(Neon.cyan)
                .shadow(color: Neon.cyan, radius: 12)
        }
        .scaleEffect(successScale)
        .padding(.top, 30)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { successScale = 1 } }
    }
}

struct CodeCell: View {
    let char: String
    let active: Bool
    @State private var blink = false

    var body: some View {
        Text(char)
            .font(.system(size: 26, weight: .semibold, design: .rounded))
            .foregroundStyle(Neon.ink)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Neon.panel))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(borderColor, lineWidth: char.isEmpty && !active ? 1 : 1.5)
            )
            .shadow(color: char.isEmpty ? (active ? Neon.magenta.opacity(blink ? 0 : 0.6) : .clear) : Neon.cyan.opacity(0.5), radius: 10)
            .scaleEffect(char.isEmpty ? 1 : 1.04)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.6).repeatForever()) { blink = true }
            }
    }

    private var borderColor: Color {
        if !char.isEmpty { return Neon.cyan }
        if active { return blink ? Neon.line : Neon.magenta }
        return Neon.line
    }
}

/// A little TV whose screen glows while we wait for the code.
struct TVGlyph: View {
    var waiting: Bool
    static let spacedLetters = !["ar", "ur", "fa", "he", "hi", "mr", "bn", "gu", "pa", "or", "ta", "te", "kn", "ml", "th"]
        .contains(appLocale.language.languageCode?.identifier ?? "")
    @State private var glow = false

    var body: some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.06, green: 0.06, blue: 0.13), Neon.base], startPoint: .top, endPoint: .bottom))
                .overlay(
                    Text(waiting ? "• • •" : L("КОД"))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        // Letter spacing breaks joined scripts (Arabic, Urdu) and Indic or Thai clusters.
                        .tracking(Self.spacedLetters ? 4 : 0)
                        .foregroundStyle(.white)
                        .shadow(color: Neon.violet, radius: glow ? 16 : 6)
                        .opacity(waiting ? (glow ? 1 : 0.3) : 0.9)
                )
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Neon.violet.opacity(0.5)))
                .shadow(color: Neon.violet.opacity(glow ? 0.6 : 0.2), radius: 20)
                .frame(width: 190, height: 100)
            Capsule().fill(Neon.line).frame(width: 70, height: 4)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

struct ShakeEffect: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(amount * .pi * 6), y: 0))
    }
}
