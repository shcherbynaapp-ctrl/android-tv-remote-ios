import Foundation

/// Every button of the remote, independent of the TV brand.
enum RemoteKey: Hashable {
    case power, input
    case up, down, left, right, ok
    case back, home, menu, info, guide, exit
    case volumeUp, volumeDown, mute
    case channelUp, channelDown
    case playPause, play, pause, stop, rewind, fastForward, previous, next
    case digit(Int)

    /// Short label shown on the display panel when the key is pressed.
    var flash: String {
        switch self {
        case .power: return "⏻"
        case .input: return L("Input").uppercased()
        case .up: return "▲"
        case .down: return "▼"
        case .left: return "◀"
        case .right: return "▶"
        case .ok: return "OK"
        case .back: return L("Back").uppercased()
        case .home: return L("Home").uppercased()
        case .menu: return L("Menu").uppercased()
        case .info: return L("Info").uppercased()
        case .guide: return L("Guide").uppercased()
        case .exit: return L("Exit").uppercased()
        case .volumeUp: return "VOL +"
        case .volumeDown: return "VOL −"
        case .mute: return L("Mute").uppercased()
        case .channelUp: return "CH ▲"
        case .channelDown: return "CH ▼"
        case .playPause, .play, .pause: return "▶︎ ❙❙"
        case .stop: return "■"
        case .rewind: return "◀◀"
        case .fastForward: return "▶▶"
        case .previous: return "|◀"
        case .next: return "▶|"
        case .digit(let n): return "\(n)"
        }
    }

    var isVolume: Bool { self == .volumeUp || self == .volumeDown || self == .mute }
}

/// Streaming apps offered on the quick launch row.
enum StreamingApp: String, CaseIterable, Identifiable {
    case netflix, youtube, prime, disney

    var id: String { rawValue }

    var title: String {
        switch self {
        case .netflix: return "Netflix"
        case .youtube: return "YouTube"
        case .prime: return "Prime Video"
        case .disney: return "Disney+"
        }
    }

    var symbol: String {
        switch self {
        case .netflix: return "n.square.fill"
        case .youtube: return "play.rectangle.fill"
        case .prime: return "play.circle.fill"
        case .disney: return "sparkles.tv.fill"
        }
    }

    var androidLink: String {
        switch self {
        case .netflix: return "https://www.netflix.com/title"
        case .youtube: return "https://www.youtube.com"
        case .prime: return "https://app.primevideo.com"
        case .disney: return "https://www.disneyplus.com"
        }
    }

    var samsungID: String {
        switch self {
        case .netflix: return "3201907018807"
        case .youtube: return "111299001912"
        case .prime: return "3201910019365"
        case .disney: return "3201901017640"
        }
    }

    var lgID: String {
        switch self {
        case .netflix: return "netflix"
        case .youtube: return "youtube.leanback.v4"
        case .prime: return "amazon"
        case .disney: return "com.disney.disneyplus-prod"
        }
    }

    var rokuID: String {
        switch self {
        case .netflix: return "12"
        case .youtube: return "837"
        case .prime: return "13"
        case .disney: return "291097"
        }
    }
}

/// Turns the package / app IDs TVs report into names people recognise.
enum AppNames {
    static func friendly(_ id: String) -> String {
        let l = id.lowercased()
        let known: [(String, String)] = [
            ("netflix", "Netflix"), ("youtube", "YouTube"), ("amazon", "Prime Video"), ("primevideo", "Prime Video"),
            ("disney", "Disney+"), ("hbo", "Max"), ("max", "Max"), ("spotify", "Spotify"), ("plex", "Plex"),
            ("twitch", "Twitch"), ("hulu", "Hulu"), ("appletv", "Apple TV"), ("apple.atve", "Apple TV"),
            ("kodi", "Kodi"), ("megogo", "MEGOGO"), ("sweet.tv", "SWEET.TV"), ("sweettv", "SWEET.TV"),
            ("ivi", "ivi"), ("kinopoisk", "Kinopoisk"), ("vlc", "VLC"), ("tvlauncher", "Home"),
            ("launcher", "Home"), ("livetv", "Live TV"), ("tv.channels", "Live TV"), ("hdmi", "HDMI"),
            ("settings", "Settings"), ("browser", "Browser"),
        ]
        for (needle, name) in known where l.contains(needle) { return name }
        if let last = id.split(separator: ".").last, id.contains(".") {
            return last.prefix(1).uppercased() + last.dropFirst()
        }
        return id
    }
}
