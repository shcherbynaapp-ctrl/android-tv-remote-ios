import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = ScreenshotMode.isOn ? UserDefaults.standard.integer(forKey: "onboardingPage") : 0

    private let pages: [(title: String, text: String)] = [
        (L("Пульт для вашего ТВ"), L("Управляйте телевизором с iPhone: кнопки, тачпад, клавиатура и любимые приложения.")),
        (L("Одна Wi-Fi сеть"), L("Телефон и телевизор должны быть подключены к одному роутеру. Разрешите доступ к локальной сети, когда iPhone спросит.")),
        (L("Сопряжение один раз"), L("На экране ТВ появится код из 6 символов. Введите его в приложении, и больше это не понадобится.")),
        (L("Неоновый пульт"), L("Стрелки, OK, назад, домой, громкость и каналы. Удерживайте громкость, чтобы менять её быстро.")),
        (L("Тачпад"), L("Свайпайте, чтобы двигаться по меню, тапните для OK. Ползунок чувствительности подстроит скорость под вас.")),
        (L("Клавиатура и приложения"), L("Откройте поиск на ТВ, напишите текст на телефоне и отправьте. Любимые приложения запускаются одним касанием.")),
        (L("Громкость кнопками iPhone"), L("Боковые кнопки телефона меняют громкость телевизора, пока пульт открыт. Это можно выключить в настройках.")),
        (L("Всё под себя"), L("Шестерёнка вверху открывает настройки: вибрация, тачпад, цвет неона и повтор этого обучения."))
    ]

    var body: some View {
        ZStack {
            NeonBackground()
            VStack(spacing: 0) {
                HStack {
                    if page > 0 {
                        Button {
                            Haptics.tap(enabled: true)
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { page -= 1 }
                        } label: {
                            Image(systemName: "chevron.backward")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Neon.muted)
                                .frame(width: 44, height: 44)
                        }
                        .padding(.leading, 8)
                        .transition(.opacity)
                        .accessibilityLabel(L("Назад"))
                    }
                    Spacer()
                    if page < pages.count - 1 {
                        Button(L("Пропустить"), action: onFinish)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Neon.muted)
                            .padding(.horizontal, 20)
                            .padding(.top, 8)
                    }
                }
                .frame(height: 44)

                TabView(selection: $page) {
                    ForEach(pages.indices, id: \.self) { i in
                        OnboardingPage(index: i, active: page == i, title: pages[i].title, text: pages[i].text)
                            .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                Text("\(page + 1) / \(pages.count)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Neon.muted)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: page)
                    .padding(.bottom, 10)
                HStack(spacing: 8) {
                    ForEach(pages.indices, id: \.self) { i in
                        Capsule()
                            .fill(i == page ? Neon.cyan : Neon.line)
                            .frame(width: i == page ? 26 : 8, height: 8)
                            .shadow(color: i == page ? Neon.cyan : .clear, radius: 6)
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: page)
                .padding(.bottom, 22)

                Button {
                    Haptics.tap(enabled: true)
                    if page < pages.count - 1 {
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { page += 1 }
                    } else {
                        onFinish()
                    }
                } label: {
                    Text(page < pages.count - 1 ? L("Далее") : L("Начать"))
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(Neon.base)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(LinearGradient(colors: [Neon.cyan, Neon.violet], startPoint: .leading, endPoint: .trailing))
                        )
                        .shadow(color: Neon.cyan.opacity(0.5), radius: 18)
                        .contentTransition(.opacity)
                }
                .buttonStyle(SpringPressStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct OnboardingPage: View {
    let index: Int
    let active: Bool
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            // The illustration gives way to the text on small screens (iPhone SE) and in
            // languages with long texts: it shrinks instead of pushing the text off screen.
            GeometryReader { geo in
                illustration
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(width: geo.size.width, height: 280)
                    .scaleEffect(min(1, geo.size.height / 280))
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(minHeight: 150, maxHeight: 280)
            .scaleEffect(active ? 1 : 0.8)
            .rotation3DEffect(.degrees(active || Motion.reduced ? 0 : 18), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .blur(radius: active ? 0 : 6)
            .opacity(active ? 1 : 0)
            .animation(.spring(response: 0.65, dampingFraction: 0.78), value: active)
            .layoutPriority(1)
            VStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Neon.ink)
                    .multilineTextAlignment(.center)
                Text(text)
                    .font(.system(size: 16))
                    .foregroundStyle(Neon.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            .offset(y: active ? 0 : 24)
            .opacity(active ? 1 : 0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1), value: active)
            .layoutPriority(2)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var illustration: some View {
        switch index {
        case 0: LogoIllustration()
        case 1: WifiIllustration()
        case 2: CodeIllustration()
        case 3: PadIllustration()
        case 4: SwipeIllustration()
        case 5: AppsIllustration()
        case 6: VolumeIllustration()
        default: SettingsIllustration()
        }
    }
}

// MARK: - Illustrations (all driven by TimelineView so they loop forever)

private struct LogoIllustration: View {
    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Ellipse()
                        .stroke([Neon.cyan, Neon.violet, Neon.magenta][i].opacity(0.7), lineWidth: 1.5)
                        .frame(width: 230, height: 90)
                        .rotationEffect(.degrees(Double(i) * 60 + t * 20))
                }
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.1, green: 0.1, blue: 0.2), Neon.base], startPoint: .top, endPoint: .bottom))
                    .frame(width: 110, height: 110)
                    .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(Neon.cyan.opacity(0.5)))
                    .shadow(color: Neon.cyan.opacity(0.4 + 0.3 * sin(t * 2)), radius: 30)
                Image(systemName: "av.remote")
                    .font(.system(size: 50, weight: .medium))
                    .foregroundStyle(LinearGradient(colors: [Neon.cyan, Neon.magenta], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Neon.cyan, radius: 8)
            }
        }
    }
}

private struct WifiIllustration: View {
    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 0) {
                Image(systemName: "iphone")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(Neon.ink)
                ZStack {
                    ForEach(0..<5, id: \.self) { i in
                        let p = (t * 0.8 + Double(i) / 5).truncatingRemainder(dividingBy: 1)
                        Circle()
                            .fill(Neon.cyan)
                            .frame(width: 8, height: 8)
                            .shadow(color: Neon.cyan, radius: 6)
                            .offset(x: -60 + p * 120, y: -18 * sin(p * .pi))
                            .opacity(sin(p * .pi))
                    }
                    Image(systemName: "wifi")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(Neon.violet)
                        .shadow(color: Neon.violet, radius: 10)
                        .offset(y: 40)
                }
                .frame(width: 140)
                Image(systemName: "tv")
                    .font(.system(size: 70, weight: .light))
                    .foregroundStyle(Neon.ink)
            }
        }
    }
}

private struct CodeIllustration: View {
    private let code = Array("7A3F1C")
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.45)) { ctx in
            let step = Int(ctx.date.timeIntervalSinceReferenceDate / 0.45) % 10
            VStack(spacing: 24) {
                Text("7A3F1C")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .tracking(6)
                    .foregroundStyle(.white)
                    .shadow(color: Neon.violet, radius: 16)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 18)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.5)))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Neon.violet.opacity(0.5)))
                HStack(spacing: 8) {
                    ForEach(0..<6, id: \.self) { i in
                        let filled = i < min(step, 6)
                        Text(filled ? String(code[i]) : "")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .foregroundStyle(Neon.ink)
                            .frame(width: 40, height: 50)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Neon.panel))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(filled ? Neon.cyan : Neon.line, lineWidth: 1.5))
                            .shadow(color: filled ? Neon.cyan.opacity(0.6) : .clear, radius: 8)
                            .scaleEffect(filled ? 1 : 0.92)
                            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: filled)
                    }
                }
                Image(systemName: step >= 7 ? "checkmark.seal.fill" : "lock.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(step >= 7 ? Neon.cyan : Neon.muted)
                    .shadow(color: step >= 7 ? Neon.cyan : .clear, radius: 10)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
    }
}

private struct PadIllustration: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let lit = Int(ctx.date.timeIntervalSinceReferenceDate / 0.5) % 5
            ZStack {
                Circle()
                    .strokeBorder(AngularGradient(colors: [Neon.cyan, Neon.violet, Neon.magenta, Neon.cyan], center: .center), lineWidth: 2)
                    .frame(width: 220, height: 220)
                    .shadow(color: Neon.violet.opacity(0.6), radius: 20)
                ForEach(0..<4, id: \.self) { i in
                    let angles: [Double] = [-90, 0, 90, 180]
                    let icons = ["chevron.up", "chevron.right", "chevron.down", "chevron.left"]
                    Image(systemName: icons[i])
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(lit == i ? Neon.cyan : Neon.ink.opacity(0.6))
                        .shadow(color: lit == i ? Neon.cyan : .clear, radius: 10)
                        .scaleEffect(lit == i ? 1.35 : 1)
                        .offset(x: 75 * cos(angles[i] * .pi / 180), y: 75 * sin(angles[i] * .pi / 180))
                        .animation(.spring(response: 0.25, dampingFraction: 0.5), value: lit)
                }
                Text("OK")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Neon.cyan)
                    .frame(width: 86, height: 86)
                    .background(Circle().fill(Color(red: 0.07, green: 0.09, blue: 0.16)))
                    .overlay(Circle().stroke(Neon.cyan.opacity(0.5)))
                    .shadow(color: Neon.cyan.opacity(lit == 4 ? 0.9 : 0.3), radius: lit == 4 ? 26 : 10)
                    .scaleEffect(lit == 4 ? 0.9 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: lit)
            }
        }
    }
}

private struct SwipeIllustration: View {
    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let p = (t / 1.6).truncatingRemainder(dividingBy: 1)
            let s = 0.5 + 0.5 * sin(t * 0.9)
            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Neon.panel)
                        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .stroke(LinearGradient(colors: [Neon.cyan.opacity(0.5), Neon.magenta.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    ForEach(0..<8, id: \.self) { i in
                        let q = max(0, p - Double(i) * 0.03)
                        Circle()
                            .fill(RadialGradient(colors: [Neon.magenta, .clear], center: .center, startRadius: 0, endRadius: 18))
                            .frame(width: 36, height: 36)
                            .offset(x: -80 + q * 160)
                            .opacity((1 - Double(i) / 8) * sin(p * .pi))
                    }
                    Image(systemName: "hand.point.up.left.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(Neon.ink)
                        .offset(x: -80 + p * 160, y: 26)
                        .opacity(sin(p * .pi))
                }
                .frame(width: 250, height: 170)
                HStack(spacing: 10) {
                    Image(systemName: "tortoise").foregroundStyle(Neon.muted)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.1)).frame(height: 5)
                        Capsule().fill(LinearGradient(colors: [Neon.violet, Neon.cyan], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 170 * s, height: 5)
                        Circle().fill(.white).frame(width: 22, height: 22)
                            .shadow(color: Neon.cyan, radius: 8)
                            .offset(x: 170 * s - 11)
                    }
                    .frame(width: 170)
                    Image(systemName: "hare").foregroundStyle(Neon.muted)
                }
            }
        }
    }
}

private struct AppsIllustration: View {
    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            VStack(spacing: 20) {
                HStack(spacing: 6) {
                    Text("Interstellar")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Neon.ink)
                    Rectangle().fill(Neon.cyan).frame(width: 2, height: 22)
                        .opacity(sin(t * 6) > 0 ? 1 : 0)
                }
                .padding(.horizontal, 18)
                .frame(width: 250, height: 50, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.4)))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Neon.cyan, lineWidth: 1.5))
                .shadow(color: Neon.cyan.opacity(0.4), radius: 12)
                HStack(spacing: 12) {
                    ForEach(Array(TVApp.all.prefix(4).enumerated()), id: \.offset) { i, app in
                        Text(app.short)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background(RoundedRectangle(cornerRadius: 16).fill(LinearGradient(colors: app.colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
                            .shadow(color: app.colors[0].opacity(0.5), radius: 10)
                            .offset(y: -8 * max(0, sin(t * 3 - Double(i) * 0.6)))
                    }
                }
            }
        }
    }
}

private struct VolumeIllustration: View {
    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let phase = (t / 2.4).truncatingRemainder(dividingBy: 1)
            let upPressed = phase < 0.5 && phase.truncatingRemainder(dividingBy: 0.25) < 0.08
            let downPressed = phase >= 0.5 && phase.truncatingRemainder(dividingBy: 0.25) < 0.08
            let level = phase < 0.5 ? 0.35 + phase * 0.9 : 0.8 - (phase - 0.5) * 0.9
            HStack(spacing: 34) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Neon.ink.opacity(0.8), lineWidth: 2)
                        .frame(width: 92, height: 180)
                    VStack(spacing: 10) {
                        Capsule().fill(upPressed ? Neon.cyan : Neon.ink.opacity(0.7))
                            .frame(width: 6, height: 34)
                            .shadow(color: upPressed ? Neon.cyan : .clear, radius: 8)
                            .offset(x: upPressed ? 2 : 0)
                        Capsule().fill(downPressed ? Neon.magenta : Neon.ink.opacity(0.7))
                            .frame(width: 6, height: 34)
                            .shadow(color: downPressed ? Neon.magenta : .clear, radius: 8)
                            .offset(x: downPressed ? 2 : 0)
                    }
                    .offset(x: -5, y: -30)
                    Image(systemName: "av.remote")
                        .font(.system(size: 30))
                        .foregroundStyle(Neon.cyan.opacity(0.8))
                        .frame(width: 92)
                }
                VStack(spacing: 14) {
                    Image(systemName: "tv")
                        .font(.system(size: 64, weight: .light))
                        .foregroundStyle(Neon.ink)
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(Neon.muted)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.1)).frame(width: 100, height: 6)
                            Capsule()
                                .fill(LinearGradient(colors: [Neon.violet, Neon.cyan], startPoint: .leading, endPoint: .trailing))
                                .frame(width: 100 * level, height: 6)
                                .shadow(color: Neon.cyan, radius: 6)
                        }
                    }
                    Text("\(Int(level * 100))")
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Neon.ink)
                }
            }
        }
    }
}

private struct SettingsIllustration: View {
    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let step = Int(t / 1.1) % 3
            ZStack {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 150))
                    .foregroundStyle(Neon.violet.opacity(0.18))
                    .rotationEffect(.degrees(t * 12))
                VStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { i in
                        let on = (i + step) % 3 != 0
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill([Neon.cyan, Neon.violet, Neon.magenta][i])
                                .frame(width: 28, height: 28)
                                .overlay(Image(systemName: ["speaker.wave.2.fill", "iphone.radiowaves.left.and.right", "paintpalette.fill"][i])
                                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white))
                            Capsule().fill(Neon.ink.opacity(0.25)).frame(width: 90, height: 8)
                            Spacer(minLength: 0)
                            Capsule()
                                .fill(on ? Neon.cyan : Color.white.opacity(0.15))
                                .frame(width: 46, height: 28)
                                .overlay(Circle().fill(.white).padding(3).offset(x: on ? 9 : -9))
                                .shadow(color: on ? Neon.cyan.opacity(0.6) : .clear, radius: 8)
                                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: on)
                        }
                        .padding(.horizontal, 14)
                        .frame(width: 250, height: 50)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Neon.panel))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Neon.line))
                    }
                }
            }
        }
    }
}
