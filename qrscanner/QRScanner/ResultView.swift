import SwiftUI

struct ResultView: View {
    @EnvironmentObject private var store: HistoryStore
    @Environment(\.openURL) private var openURL
    let item: ScanItem
    @State private var copied = false

    private var kind: ScanKind { item.kind }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                content
                primaryButton
                secondaryButtons
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .sensoryFeedback(.success, trigger: copied) { _, new in new }
    }

    private var header: some View {
        HStack(spacing: 14) {
            KindBadge(kind: kind, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title).font(.title3.bold())
                Text("\(item.symbologyName) · \(item.date.formatted(.relative(presentation: .named)))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button { store.toggleFavorite(item) } label: {
                Image(systemName: store.isFavorite(item) ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(store.isFavorite(item) ? .yellow : .secondary)
                    .frame(width: 44, height: 44)
                    .background(.quaternary, in: Circle())
            }
            .accessibilityLabel("Favorite")
        }
    }

    @ViewBuilder private var content: some View {
        if case .wifi(let ssid, let password, let security) = kind {
            VStack(spacing: 0) {
                row("Network", ssid)
                Divider()
                row("Password", password.isEmpty ? "—" : password)
                if !security.isEmpty && security.lowercased() != "nopass" {
                    Divider()
                    row("Security", security)
                }
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            Text(item.payload)
                .font(.body.monospaced())
                .textSelection(.enabled)
                .lineLimit(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).bold().textSelection(.enabled)
        }
        .padding(16)
    }

    @ViewBuilder private var primaryButton: some View {
        switch kind {
        case .url(let u): action("Open link", "safari.fill") { open(u, "open_url") }
        case .geo(let u): action("Open in Maps", "map.fill") { open(u, "open_map") }
        case .email(let e): action("Write email", "envelope.fill") { open(URL(string: "mailto:\(e)"), "email") }
        case .phone(let n): action("Call", "phone.fill") { open(URL(string: "tel:\(n.filter { !$0.isWhitespace })"), "call") }
        case .sms(let n): action("Send message", "message.fill") { open(URL(string: "sms:\(n)"), "sms") }
        case .wifi(_, let password, _):
            action("Copy password", "key.fill") { copy(password, "copy_wifi") }
        case .product(let code): action("Find product", "magnifyingglass") { search(code) }
        case .contact, .text: action("Search the web", "magnifyingglass") { search(item.payload) }
        }
    }

    private var secondaryButtons: some View {
        HStack(spacing: 12) {
            Button { copy(item.payload, "copy") } label: {
                SecondaryLabel(title: copied ? "Copied" : "Copy", symbol: copied ? "checkmark" : "doc.on.doc")
            }
            ShareLink(item: item.payload) { SecondaryLabel(title: "Share", symbol: "square.and.arrow.up") }
                .simultaneousGesture(TapGesture().onEnded { AppAnalytics.log("action", ["name": "share"]) })
        }
        .buttonStyle(.plain)
    }

    private func action(_ title: LocalizedStringKey, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 18))
    }

    private func open(_ url: URL?, _ name: String) {
        guard let url else { return }
        AppAnalytics.log("action", ["name": name])
        ReviewPolicy.action()
        openURL(url)
    }

    private func search(_ text: String) {
        var c = URLComponents(string: "https://www.google.com/search")!
        c.queryItems = [URLQueryItem(name: "q", value: text)]
        open(c.url, "search")
    }

    private func copy(_ text: String, _ name: String) {
        UIPasteboard.general.string = text
        AppAnalytics.log("action", ["name": name])
        ReviewPolicy.action()
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }
}

private struct SecondaryLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentTransition(.symbolEffect(.replace))
    }
}

struct KindBadge: View {
    let kind: ScanKind
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: kind.icon)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(kind.color.gradient, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}
