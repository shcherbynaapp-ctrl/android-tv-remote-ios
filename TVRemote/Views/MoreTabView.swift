import SwiftUI

struct MoreTabView: View {
    @EnvironmentObject var model: AppModel
    @State private var text = ScreenshotMode.isOn ? "lofi music" : ""
    @State private var sentPulse = false
    @State private var hint: String?
    @State private var appeared = false
    @FocusState private var typing: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                SectionLabel(text: L("Клавиатура"))
                keyboard.stagger(0, appeared)
                keyboardHint

                SectionLabel(text: L("Приложения"))
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Array(TVApp.all.enumerated()), id: \.element.id) { index, app in
                        AppTile(app: app).stagger(index + 1, appeared)
                    }
                }

                SectionLabel(text: L("Цифры"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach([TVKey.num1, .num2, .num3, .num4, .num5, .num6, .num7, .num8, .num9, .num0], id: \.rawValue) { key in
                        Button { model.press(key) } label: {
                            Text("\(key.rawValue - TVKey.num0.rawValue)")
                                .font(.system(size: 18, weight: .semibold, design: .rounded))
                        }
                        .buttonStyle(GlassKeyStyle(cornerRadius: 14, height: 44))
                    }
                }
                // Digits keep the 1…0 order like a phone keypad, also in right-to-left languages.
                .environment(\.layoutDirection, .leftToRight)
                .stagger(9, appeared)

                SectionLabel(text: L("Кнопки"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    extra(.settings, "gearshape", L("Настройки ТВ"))
                    extra(.assistant, "mic", L("Ассистент"))
                    extra(.guide, "list.bullet.rectangle", L("Гид"))
                    extra(.info, "info.circle", L("Инфо"))
                    extra(.captions, "captions.bubble", L("Субтитры"))
                    extra(.search, "magnifyingglass", L("Поиск"))
                    extra(.previous, "backward.end.fill", L("Пред."))
                    extra(.next, "forward.end.fill", L("След."))
                }
                .stagger(10, appeared)

            }
            .padding(.bottom, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { appeared = true }
    }

    private var keyboard: some View {
        HStack(spacing: 8) {
            TextField("", text: $text, prompt: Text(L("Текст для поиска на ТВ")).foregroundColor(Neon.muted))
                .font(.system(size: 16))
                .foregroundStyle(Neon.ink)
                .focused($typing)
                .submitLabel(.send)
                .onSubmit(send)
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.35)))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(typing ? Neon.cyan : Neon.line, lineWidth: typing ? 1.5 : 1)
                )
                .shadow(color: Neon.cyan.opacity(typing ? 0.4 : 0), radius: 12)
                .animation(.easeInOut(duration: 0.25), value: typing)
            Button { model.press(.delete) } label: { Image(systemName: "delete.backward") }
                .buttonStyle(GlassKeyStyle(glow: Neon.magenta, cornerRadius: 16, height: 50))
                .frame(width: 48)
            Button { model.press(.enter) } label: { Image(systemName: "return") }
                .buttonStyle(GlassKeyStyle(cornerRadius: 16, height: 50))
                .frame(width: 48)
            Button(action: send) {
                Image(systemName: "paperplane.fill")
                    .rotationEffect(.degrees(sentPulse ? 45 : 0))
                    .offset(x: sentPulse ? 6 : 0, y: sentPulse ? -6 : 0)
            }
            .buttonStyle(GlassKeyStyle(cornerRadius: 16, height: 50))
            .frame(width: 48)
        }
    }

    private var keyboardHint: some View {
        Text(hint ?? L("Откройте поиск на ТВ, напишите текст и отправьте его. Кнопка ⏎ подтверждает поиск."))
            .font(.system(size: 12))
            .foregroundStyle(hint == nil ? Neon.muted : Neon.magenta)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeInOut, value: hint)
    }

    private func send() {
        guard !text.isEmpty else { return }
        guard model.sendText(text) else {
            withAnimation { hint = L("Чтобы печатать не латиницей, сначала откройте поле поиска на телевизоре.") }
            Haptics.error(enabled: model.hapticsOn)
            return
        }
        hint = nil
        withAnimation(.spring(response: 0.25, dampingFraction: 0.4)) { sentPulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation(.spring()) { sentPulse = false }
            text = ""
        }
    }

    private func extra(_ key: TVKey, _ icon: String, _ title: String) -> some View {
        Button { model.press(key) } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18))
                Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(GlassKeyStyle(cornerRadius: 16, height: 60))
    }

}

struct AppTile: View {
    @EnvironmentObject var model: AppModel
    let app: TVApp

    var body: some View {
        Button { model.open(app) } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: app.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(
                        Text(app.short)
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                    )
                    .shadow(color: app.colors[0].opacity(0.45), radius: 10, y: 4)
                Text(app.name)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Neon.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(SpringPressStyle())
    }
}

extension View {
    /// Staggered "rise" entrance animation.
    func stagger(_ index: Int, _ visible: Bool) -> some View {
        self
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 18)
            .scaleEffect(visible ? 1 : 0.97)
            .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(Double(index) * 0.04), value: visible)
    }
}
