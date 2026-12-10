import SwiftUI

struct ScanItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var payload: String
    var symbology: String
    var date = Date()
    var favorite = false

    init(payload: String, symbology: String, minutesAgo: Double = 0, favorite: Bool = false) {
        self.payload = payload
        self.symbology = symbology
        self.date = Date().addingTimeInterval(-minutesAgo * 60)
        self.favorite = favorite
    }

    var kind: ScanKind { ScanKind(payload: payload, symbology: symbology) }
}

enum ScanKind {
    case url(URL)
    case wifi(ssid: String, password: String, security: String)
    case email(String)
    case phone(String)
    case sms(String)
    case geo(URL)
    case contact
    case product(String)
    case text

    init(payload raw: String, symbology: String) {
        let p = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let low = p.lowercased()
        if low.hasPrefix("wifi:") {
            var f: [String: String] = [:]
            var key = "", value = "", inKey = true, escape = false
            for ch in p.dropFirst(5) {
                if escape { value.append(ch); escape = false; continue }
                if ch == "\\" && !inKey { escape = true; continue }
                if inKey { if ch == ":" { inKey = false } else { key.append(ch) } }
                else if ch == ";" { f[key.uppercased()] = value; key = ""; value = ""; inKey = true }
                else { value.append(ch) }
            }
            if !key.isEmpty { f[key.uppercased()] = value }
            self = .wifi(ssid: f["S"] ?? "", password: f["P"] ?? "", security: f["T"] ?? "")
        } else if low.hasPrefix("mailto:") {
            self = .email(String(p.dropFirst(7)).components(separatedBy: "?")[0])
        } else if low.hasPrefix("matmsg:") {
            let to = p.components(separatedBy: "TO:").dropFirst().first?.components(separatedBy: ";").first ?? ""
            self = .email(to)
        } else if low.hasPrefix("tel:") {
            self = .phone(String(p.dropFirst(4)))
        } else if low.hasPrefix("smsto:") || low.hasPrefix("sms:") {
            let rest = p.drop(while: { $0 != ":" }).dropFirst()
            self = .sms(rest.components(separatedBy: ":")[0])
        } else if low.hasPrefix("geo:") {
            let ll = p.dropFirst(4).components(separatedBy: "?")[0]
            self = URL(string: "https://maps.apple.com/?ll=\(ll)").map { .geo($0) } ?? .text
        } else if low.hasPrefix("begin:vcard") || low.hasPrefix("mecard:") {
            self = .contact
        } else if low.hasPrefix("http://") || low.hasPrefix("https://"), let u = URL(string: p) {
            self = (u.host?.hasPrefix("maps.apple.com") == true) ? .geo(u) : .url(u)
        } else if low.hasPrefix("www."), !p.contains(" "), let u = URL(string: "https://" + p) {
            self = .url(u)
        } else if p.allSatisfy(\.isNumber), [8, 12, 13, 14].contains(p.count) {
            self = .product(p)
        } else {
            self = .text
        }
    }

    var title: String {
        switch self {
        case .url: String(localized: "Link")
        case .wifi: String(localized: "Wi-Fi")
        case .email: String(localized: "Email")
        case .phone: String(localized: "Phone")
        case .sms: String(localized: "Message")
        case .geo: String(localized: "Location")
        case .contact: String(localized: "Contact")
        case .product: String(localized: "Product")
        case .text: String(localized: "Text")
        }
    }

    var icon: String {
        switch self {
        case .url: "link"
        case .wifi: "wifi"
        case .email: "envelope.fill"
        case .phone: "phone.fill"
        case .sms: "message.fill"
        case .geo: "mappin.and.ellipse"
        case .contact: "person.crop.circle.fill"
        case .product: "barcode"
        case .text: "text.alignleft"
        }
    }

    var color: Color {
        switch self {
        case .url: .blue
        case .wifi: .teal
        case .email: .indigo
        case .phone, .sms: .green
        case .geo: .red
        case .contact: .orange
        case .product: .purple
        case .text: .gray
        }
    }

    var analyticsName: String {
        switch self {
        case .url: "url"
        case .wifi: "wifi"
        case .email: "email"
        case .phone: "phone"
        case .sms: "sms"
        case .geo: "geo"
        case .contact: "contact"
        case .product: "product"
        case .text: "text"
        }
    }
}

extension ScanItem {
    /// Short line for lists.
    var display: String {
        switch kind {
        case .url(let u): return (u.host ?? payload) + (u.path.count > 1 ? u.path : "")
        case .wifi(let ssid, _, _): return ssid
        case .email(let e), .phone(let e), .sms(let e), .product(let e): return e.isEmpty ? payload : e
        case .contact:
            let name = payload.components(separatedBy: .newlines)
                .first { $0.uppercased().hasPrefix("FN:") }?.dropFirst(3)
            return name.map(String.init) ?? payload
        default: return payload
        }
    }

    var symbologyName: String {
        symbology.replacingOccurrences(of: "VNBarcodeSymbology", with: "")
    }
}

@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var items: [ScanItem] = []
    private let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("history.json")

    init() {
        if ScreenshotMode.isOn { items = ScreenshotMode.samples; return }
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([ScanItem].self, from: data) { items = decoded }
    }

    /// Adds a scan to the top; the same code scanned again just moves up.
    @discardableResult
    func add(payload: String, symbology: String) -> ScanItem {
        var item = ScanItem(payload: payload, symbology: symbology)
        if let i = items.firstIndex(where: { $0.payload == payload }) {
            item.id = items[i].id
            item.favorite = items[i].favorite
            items.remove(at: i)
        }
        items.insert(item, at: 0)
        if items.count > 1000 { items.removeLast(items.count - 1000) }
        save()
        return item
    }

    func toggleFavorite(_ item: ScanItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i].favorite.toggle()
        save()
    }

    func isFavorite(_ item: ScanItem) -> Bool { items.first { $0.id == item.id }?.favorite ?? false }

    func delete(_ ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func save() {
        guard !ScreenshotMode.isOn else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(items).write(to: url, options: [.atomic, .completeFileProtection])
    }
}
