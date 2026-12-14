import SwiftUI

/// The control protocol a TV speaks over Wi-Fi.
enum TVPlatform: String, Codable, CaseIterable, Identifiable {
    case samsung, lg, androidTV, roku, sony, vizio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .samsung: return "Samsung Smart TV"
        case .lg: return "LG webOS"
        case .androidTV: return "Google TV · Android TV"
        case .roku: return "Roku"
        case .sony: return "Sony Bravia"
        case .vizio: return "Vizio SmartCast"
        }
    }

    var short: String {
        switch self {
        case .samsung: return "SAMSUNG"
        case .lg: return "LG"
        case .androidTV: return "GOOGLE TV"
        case .roku: return "ROKU"
        case .sony: return "SONY"
        case .vizio: return "VIZIO"
        }
    }

    var tint: Color {
        switch self {
        case .samsung: return Color(red: 0.25, green: 0.55, blue: 1.0)
        case .lg: return Color(red: 1.0, green: 0.27, blue: 0.45)
        case .androidTV: return Color(red: 0.30, green: 0.85, blue: 0.55)
        case .roku: return Color(red: 0.62, green: 0.40, blue: 1.0)
        case .sony: return Color(red: 0.85, green: 0.88, blue: 0.95)
        case .vizio: return Color(red: 1.0, green: 0.65, blue: 0.25)
        }
    }

    /// How the TV lets a new phone in.
    var pairingHint: String {
        switch self {
        case .samsung, .lg: return L("The TV will ask you to allow the connection. Press Allow with your TV remote.")
        case .androidTV: return L("The TV will show a code. Type it on your iPhone.")
        case .roku: return L("No pairing needed.")
        case .sony: return L("Uses the Pre-Shared Key you set on the TV.")
        case .vizio: return L("The TV will show a PIN. Type it on your iPhone.")
        }
    }

    var supportsText: Bool { self != .vizio }
    var supportsApps: Bool { self != .vizio && self != .sony }
}

/// A brand the user may own, and the platforms its TVs use.
struct TVBrand: Identifiable, Hashable {
    let name: String
    let platforms: [TVPlatform]
    var id: String { name }

    static let all: [TVBrand] = [
        TVBrand(name: "Samsung", platforms: [.samsung]),
        TVBrand(name: "LG", platforms: [.lg]),
        TVBrand(name: "Xiaomi", platforms: [.androidTV]),
        TVBrand(name: "Sony", platforms: [.androidTV, .sony]),
        TVBrand(name: "TCL", platforms: [.androidTV, .roku]),
        TVBrand(name: "Hisense", platforms: [.androidTV, .roku]),
        TVBrand(name: "Philips", platforms: [.androidTV]),
        TVBrand(name: "Roku", platforms: [.roku]),
        TVBrand(name: "Vizio", platforms: [.vizio]),
        TVBrand(name: "Sharp", platforms: [.androidTV, .roku]),
        TVBrand(name: "Nokia", platforms: [.androidTV]),
        TVBrand(name: "Kivi", platforms: [.androidTV]),
        TVBrand(name: "Thomson", platforms: [.androidTV]),
        TVBrand(name: "Skyworth", platforms: [.androidTV]),
        TVBrand(name: "Haier", platforms: [.androidTV]),
        TVBrand(name: "Panasonic", platforms: [.androidTV]),
        TVBrand(name: "Toshiba", platforms: [.androidTV]),
        TVBrand(name: "Chromecast", platforms: [.androidTV]),
        TVBrand(name: "NVIDIA Shield", platforms: [.androidTV]),
        TVBrand(name: "Google TV", platforms: [.androidTV]),
    ]

    /// Short help shown after the brand is picked.
    var tip: String {
        switch name {
        case "Samsung": return L("Samsung Smart TVs from 2016 and newer (Tizen) work directly over Wi-Fi.")
        case "LG": return L("LG webOS TVs work directly over Wi-Fi. Turn on “LG Connect Apps” if your TV asks.")
        case "Roku": return L("Roku TVs and Roku players work right away, no pairing.")
        case "Vizio": return L("Vizio SmartCast TVs pair with a PIN shown on the screen.")
        case "Sony": return L("Sony Google TV and Android TV models pair with a code. Older Bravia models use IP control.")
        case "TCL", "Hisense", "Sharp": return L("Google TV, Android TV and Roku TV models are supported.")
        case "Panasonic", "Toshiba": return L("Models with Google TV or Android TV are supported.")
        default: return L("Works through Google TV / Android TV: the TV shows a code, you type it once.")
        }
    }
}
