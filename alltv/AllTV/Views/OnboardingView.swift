import SwiftUI

/// Five short pages: every brand → pick yours → Wi-Fi → the display → free.
struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0
    @AppStorage("myBrand") private var myBrand = ""
    private let pages = 5

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < pages - 1 {
                    Button("Skip") { finish() }.font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 20)
            TabView(selection: $page) {
                BrandsHero().tag(0)
                BrandPicker(selected: $myBrand).tag(1)
                WiFiPage().tag(2)
                DisplayDemoPage().tag(3)
                FreePage().tag(4)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.spring(response: 0.5, dampingFraction: 0.85), value: page)
            HStack(spacing: 8) {
                ForEach(0..<pages, id: \.self) { i in
                    Capsule().fill(i == page ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.2)))
                        .frame(width: i == page ? 26 : 8, height: 8)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: page)
            .padding(.vertical, 18)
            PrimaryButton(title: page == pages - 1 ? "Find my TV" : (page == 1 && myBrand.isEmpty ? "Not sure, continue" : "Continue")) {
                if page < pages - 1 { page += 1 } else { finish() }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .onAppear {
            if ScreenshotMode.scene == "brands" { page = 1; myBrand = "Xiaomi" }
        }
    }

    private func finish() {
        AppAnalytics.log("onboarding_done", ["brand": myBrand])
        onFinish()
    }
}

private struct PageTitle: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        VStack(spacing: 10) {
            Text(title).font(.system(size: 30, weight: .heavy, design: .rounded)).multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            Text(subtitle).font(.body).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 28)
    }
}

/// Page 1: brand names flowing past a glowing TV.
private struct BrandsHero: View {
    @State private var glow = false
    private let rowA = ["Samsung", "LG", "Xiaomi", "Sony", "TCL", "Hisense", "Philips"]
    private let rowB = ["Roku", "Vizio", "Google TV", "Android TV", "Sharp", "Nokia", "Kivi", "Thomson"]

    var body: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)
            ZStack {
                RoundedRectangle(cornerRadius: 22).fill(Theme.accent).frame(width: 230, height: 140).blur(radius: glow ? 40 : 26)
                    .opacity(0.65)
                RoundedRectangle(cornerRadius: 18).fill(Theme.lcd).frame(width: 220, height: 132)
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.25), lineWidth: 2))
                VStack(spacing: 6) {
                    Image(systemName: "appletvremote.gen4.fill").font(.system(size: 40)).foregroundStyle(Theme.accent)
                    Text(verbatim: "Wi-Fi").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Theme.cyan)
                }
                Capsule().fill(.white.opacity(0.25)).frame(width: 60, height: 5).offset(y: 80)
            }
            .onAppear { withAnimation(.easeInOut(duration: 2).repeatForever()) { glow = true } }
            VStack(spacing: 12) {
                Marquee(items: rowA, speed: 34)
                Marquee(items: rowB, speed: -28)
            }
            PageTitle(title: "One remote for every TV",
                      subtitle: "Samsung, LG, Xiaomi, Sony, TCL, Hisense, Philips, Roku, Vizio and any Google TV or Android TV.")
            Spacer(minLength: 0)
        }
    }
}

/// Endless row of brand chips.
struct Marquee: View {
    let items: [String]
    let speed: Double
    @State private var width: CGFloat = 1

    var body: some View {
        TimelineView(.animation(paused: ScreenshotMode.isOn)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let shift = CGFloat((t * abs(speed)).truncatingRemainder(dividingBy: Double(max(width, 1))))
            HStack(spacing: 10) {
                row.background(GeometryReader { g in Color.clear.onAppear { width = g.size.width + 10 } })
                row
                row
            }
            .offset(x: speed > 0 ? -shift : shift - width)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 40)
        .clipped()
        .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .leading, endPoint: .trailing))
    }

    private var row: some View {
        HStack(spacing: 10) {
            ForEach(items, id: \.self) { name in
                Text(verbatim: name)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .padding(.horizontal, 16).frame(height: 38)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .overlay(Capsule().strokeBorder(Theme.stroke))
                    .fixedSize()
            }
        }
    }
}

/// Page 2: which TV do you have?
struct BrandPicker: View {
    @Binding var selected: String
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(spacing: 18) {
            PageTitle(title: "What TV do you have?", subtitle: "Pick your brand and we’ll show how it connects.")
                .padding(.top, 6)
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(TVBrand.all) { brand in
                        let on = brand.name == selected
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { selected = on ? "" : brand.name }
                        } label: {
                            Text(verbatim: brand.name)
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(RoundedRectangle(cornerRadius: 16)
                                    .fill(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surface)))
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on ? .white.opacity(0.5) : Theme.stroke))
                                .overlay(alignment: .topTrailing) {
                                    if on {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.white).padding(5)
                                            .transition(.scale.combined(with: .opacity))
                                    }
                                }
                                .scaleEffect(on ? 1.04 : 1)
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(PressStyle(glow: Theme.violet))
                    }
                }
                .padding(.horizontal, 24)
            }
            if let brand = TVBrand.all.first(where: { $0.name == selected }) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark.seal.fill").font(.title3).foregroundStyle(Theme.green)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) { ForEach(brand.platforms) { PlatformBadge(platform: $0) } }
                        Text(brand.tip).font(.footnote).foregroundStyle(.white.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 18).fill(Theme.green.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.green.opacity(0.3)))
                .padding(.horizontal, 24)
                .id(brand.name)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

/// Page 3: phone and TV talk over Wi-Fi.
private struct WiFiPage: View {
    @State private var phase = 0.0

    var body: some View {
        VStack(spacing: 30) {
            Spacer(minLength: 0)
            HStack(spacing: 18) {
                Image(systemName: "iphone.gen3").font(.system(size: 64, weight: .light))
                TimelineView(.animation(paused: ScreenshotMode.isOn)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 10) {
                        ForEach(0..<5, id: \.self) { i in
                            Circle().fill(Theme.cyan)
                                .frame(width: 9, height: 9)
                                .opacity(0.25 + 0.75 * max(0, sin(t * 4 - Double(i) * 0.8)))
                                .shadow(color: Theme.cyan, radius: 4)
                        }
                    }
                }
                .frame(width: 90)
                Image(systemName: "tv").font(.system(size: 72, weight: .light))
            }
            .foregroundStyle(.white)
            .frame(height: 140)
            PageTitle(title: "Works over Wi-Fi", subtitle: "No IR blaster needed. Your iPhone talks to the TV through your home network.")
            VStack(alignment: .leading, spacing: 14) {
                bullet("wifi", "iPhone and TV on the same Wi-Fi")
                bullet("power", "TV switched on")
                bullet("lock.shield", "Allow Local Network access when iOS asks")
            }
            .padding(.horizontal, 36)
            Spacer(minLength: 0)
        }
    }

    private func bullet(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.cyan)
                .frame(width: 36, height: 36).background(Circle().fill(Theme.cyan.opacity(0.12)))
            Text(text).font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
        }
    }
}

/// Page 4: the display panel, live.
private struct DisplayDemoPage: View {
    @StateObject private var demo = RemoteModel.demo()
    @State private var timer: Timer?

    var body: some View {
        VStack(spacing: 30) {
            Spacer(minLength: 0)
            DisplayPanel(onFindTV: {}).environmentObject(demo).padding(.horizontal, 24).allowsHitTesting(false)
            PageTitle(title: "Everything at a glance",
                      subtitle: "Volume level, the app on screen and the connection status, right above your buttons.")
            HStack(spacing: 22) {
                feature("hand.draw.fill", "Touchpad")
                feature("keyboard.fill", "Keyboard")
                feature("play.rectangle.on.rectangle.fill", "Apps")
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            guard !ScreenshotMode.isOn else { return }
            timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { _ in
                MainActor.assumeIsolated {
                    let t = Date().timeIntervalSinceReferenceDate
                    demo.demoVolume(23 + Int((11 * sin(t * 0.9)).rounded()))
                }
            }
        }
        .onDisappear { timer?.invalidate() }
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(Theme.accent)
                .frame(width: 58, height: 58).background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
        }
    }
}

/// Page 5: free, no ads.
private struct FreePage: View {
    @State private var shown = 0

    var body: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)
            ZStack {
                Circle().fill(Theme.accent).frame(width: 120).blur(radius: 30).opacity(0.7)
                Image(systemName: "gift.fill").font(.system(size: 56)).foregroundStyle(.white)
                    .symbolEffect(.bounce, value: shown)
            }
            PageTitle(title: "Free. No ads.", subtitle: "Every button, every TV brand. No sign-up.")
            VStack(alignment: .leading, spacing: 14) {
                row(0, "All buttons and features")
                row(1, "No ads, no pop-ups")
                row(2, "No account needed")
                row(3, "Works with many TVs at home")
            }
            .padding(.horizontal, 44)
            Spacer(minLength: 0)
        }
        .onAppear {
            for i in 1...4 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15 * Double(i)) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { shown = i }
                }
            }
        }
    }

    private func row(_ i: Int, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green).font(.title3)
            Text(text).font(.body.weight(.semibold))
            Spacer(minLength: 0)
        }
        .opacity(shown > i || ScreenshotMode.isOn ? 1 : 0)
        .offset(x: shown > i || ScreenshotMode.isOn ? 0 : -30)
    }
}

extension RemoteModel {
    /// A model that shows a fake connected TV for the onboarding demo.
    static func demo() -> RemoteModel {
        let m = RemoteModel()
        m.setDemo()
        return m
    }
}
