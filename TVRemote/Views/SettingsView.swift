import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage("volumeButtons") private var volumeButtons = true
    @AppStorage("hapticStrength") private var hapticStrength = 1
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("startTab") private var startTab = RemoteTab.remote.rawValue
    @AppStorage("touchSensitivityLevel") private var touchLevel = 0.5
    @AppStorage("accent") private var accent = Accent.violet.rawValue
    @AppStorage("reduceMotion") private var reduceMotion = false
    @AppStorage("onboardingDone") private var onboardingDone = true

    @State private var appeared = false

    private static let site = "https://shcherbynaapp-ctrl.github.io/android-tv-remote-ios"

    var body: some View {
        ZStack {
            NeonBackground()
            VStack(spacing: 0) {
                header
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        control.stagger(0, appeared)
                        touchpad.stagger(1, appeared)
                        look.stagger(2, appeared)
                        help.stagger(3, appeared)
                        about.stagger(4, appeared)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                }
            }
        }
        .preferredColorScheme(.dark)
        .id(accent)
        .onAppear { appeared = true }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Настройки"))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(Neon.ink)
                Text(model.current?.name ?? L("Телевизор не выбран"))
                    .font(.system(size: 14))
                    .foregroundStyle(Neon.muted)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
            }
            .buttonStyle(GlassKeyStyle(cornerRadius: 20, height: 40))
            .frame(width: 40)
            .accessibilityLabel(L("Закрыть"))
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }

    // MARK: Sections

    private var control: some View {
        SettingsSection(title: L("Управление")) {
            ToggleRow(icon: "speaker.wave.2.fill", tint: Neon.cyan,
                      title: L("Громкость кнопками iPhone"),
                      subtitle: L("Боковые кнопки телефона меняют громкость ТВ"),
                      isOn: $volumeButtons)
            RowDivider()
            ToggleRow(icon: "iphone.radiowaves.left.and.right", tint: Neon.violet,
                      title: L("Вибро-отклик"), subtitle: nil, isOn: $model.hapticsOn)
            if model.hapticsOn {
                SegmentedPicker(options: [(0, L("Мягкий")), (1, L("Средний")), (2, L("Сильный"))],
                                selection: $hapticStrength)
                    .padding(.leading, 46)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .onChange(of: hapticStrength) { _ in Haptics.tap(enabled: true) }
            }
            RowDivider()
            ToggleRow(icon: "sun.max.fill", tint: Color.orange,
                      title: L("Не гасить экран"),
                      subtitle: L("Пока пульт открыт, экран iPhone не выключается"),
                      isOn: $keepAwake)
            RowDivider()
            VStack(alignment: .leading, spacing: 10) {
                RowTitle(icon: "rectangle.stack.fill", tint: Neon.magenta, title: L("Вкладка при запуске"), subtitle: nil)
                SegmentedPicker(options: RemoteTab.allCases.map { ($0.rawValue, $0.title) }, selection: $startTab)
                    .padding(.leading, 46)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.hapticsOn)
    }

    private var touchpad: some View {
        SettingsSection(title: L("Тачпад")) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    RowTitle(icon: "hand.draw.fill", tint: Neon.cyan, title: L("Чувствительность"), subtitle: nil)
                    Spacer()
                    Text(String(format: sensitivity < 10 ? "%.1f×" : "%.0f×", sensitivity))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Neon.cyan)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: sensitivity)
                }
                HStack(spacing: 10) {
                    Image(systemName: "tortoise").foregroundStyle(Neon.muted)
                    Slider(value: $touchLevel, in: 0...1).tint(Neon.cyan)
                    Image(systemName: "hare").foregroundStyle(Neon.muted)
                }
                .padding(.leading, 46)
            }
        }
    }

    private var look: some View {
        SettingsSection(title: L("Оформление")) {
            VStack(alignment: .leading, spacing: 12) {
                RowTitle(icon: "paintpalette.fill", tint: Neon.violet, title: L("Цвет неона"), subtitle: nil)
                AccentPicker(selection: $accent)
                    .padding(.leading, 46)
            }
            RowDivider()
            ToggleRow(icon: "sparkles", tint: Neon.magenta,
                      title: L("Меньше анимации"),
                      subtitle: L("Спокойный фон и меньше движения, экономит батарею"),
                      isOn: $reduceMotion)
        }
    }

    private var help: some View {
        SettingsSection(title: L("Помощь")) {
            LinkRow(icon: "graduationcap.fill", tint: Neon.cyan, title: L("Пройти обучение заново")) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { onboardingDone = false }
                }
            }
            RowDivider()
            LinkRow(icon: "tv.fill", tint: Neon.violet, title: L("Телевизоры")) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.showDevices = true }
            }
            RowDivider()
            LinkRow(icon: "star.fill", tint: Color.yellow, title: L("Оценить приложение"), external: true) {
                // requestReview() is silently ignored by iOS after a rating or 3 prompts a year,
                // so the button opens the App Store review page instead.
                ReviewPolicy.finish()
                openURL(ReviewPolicy.writeReviewURL)
            }
            RowDivider()
            LinkRow(icon: "questionmark.bubble.fill", tint: Color.green, title: L("Поддержка"), external: true) {
                if let url = URL(string: Self.site + "/support/") { openURL(url) }
            }
            RowDivider()
            LinkRow(icon: "hand.raised.fill", tint: Color.blue, title: L("Конфиденциальность"), external: true) {
                if let url = URL(string: Self.site + "/privacy/") { openURL(url) }
            }
        }
    }

    private var about: some View {
        VStack(spacing: 6) {
            Image(systemName: "tv.and.mediabox")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(LinearGradient(colors: [Neon.cyan, Neon.magenta], startPoint: .top, endPoint: .bottom))
                .shadow(color: Neon.cyan.opacity(0.6), radius: 8)
            Text("Universal TV Remote: Smart")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Neon.ink)
            Text(String(format: L("Версия %@ (%@)"), version, build))
                .font(.system(size: 12))
                .foregroundStyle(Neon.muted)
            Text(L("Приложение не связано с Google, Sony, TCL, Philips, Hisense или Xiaomi."))
                .font(.system(size: 11))
                .foregroundStyle(Neon.muted.opacity(0.8))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private var sensitivity: Double { 0.5 * pow(100, touchLevel) }
    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }
    private var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1" }
}

// MARK: - Building blocks

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: title.uppercased(with: appLocale))
                .padding(.leading, 6)
            VStack(alignment: .leading, spacing: 12) { content }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Neon.panel))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Neon.line))
        }
    }
}

private struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Neon.line).frame(height: 1).padding(.leading, 46)
    }
}

private struct IconChip: View {
    let icon: String
    let tint: Color
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [tint, tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .shadow(color: tint.opacity(0.45), radius: 6)
    }
}

private struct RowTitle: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String?

    var body: some View {
        HStack(spacing: 14) {
            IconChip(icon: icon, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Neon.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Neon.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct ToggleRow: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            RowTitle(icon: icon, tint: tint, title: title, subtitle: subtitle)
        }
        .tint(Neon.cyan)
        .onChange(of: isOn) { _ in Haptics.tap(enabled: true) }
    }
}

private struct LinkRow: View {
    let icon: String
    let tint: Color
    let title: String
    var external = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                RowTitle(icon: icon, tint: tint, title: title, subtitle: nil)
                Spacer()
                Image(systemName: external ? "arrow.up.right" : "chevron.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Neon.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
    }
}

private struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Neon segmented control with a sliding glowing pill.
struct SegmentedPicker<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options.indices, id: \.self) { index in
                let value = options[index].0
                let title = options[index].1
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { selection = value }
                } label: {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(selection == value ? Neon.base : Neon.ink.opacity(0.8))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background {
                            if selection == value {
                                Capsule()
                                    .fill(Neon.cyan)
                                    .shadow(color: Neon.cyan.opacity(0.6), radius: 8)
                                    .matchedGeometryEffect(id: "pill", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .overlay(Capsule().stroke(Neon.line))
    }
}

private struct AccentPicker: View {
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Accent.allCases) { accent in
                let selected = selection == accent.rawValue
                Button {
                    Haptics.tap(enabled: true)
                    withAnimation(.easeInOut(duration: 0.35)) { selection = accent.rawValue }
                } label: {
                    VStack(spacing: 6) {
                        Circle()
                            .fill(RadialGradient(colors: [accent.color, accent.color.opacity(0.5)], center: .topLeading, startRadius: 0, endRadius: 34))
                            .frame(width: 34, height: 34)
                            .shadow(color: accent.color.opacity(selected ? 0.9 : 0.3), radius: selected ? 12 : 4)
                            .overlay(Circle().stroke(Color.white.opacity(selected ? 0.9 : 0), lineWidth: 2).padding(-4))
                            .scaleEffect(selected ? 1.08 : 1)
                        Text(accent.title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(selected ? Neon.ink : Neon.muted)
                    }
                }
                .buttonStyle(SpringPressStyle())
                .accessibilityLabel(accent.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
