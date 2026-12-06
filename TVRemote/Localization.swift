import Foundation

/// Looks up a user-facing string in Localizable.xcstrings. Keys are the Russian source text.
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

/// The language the app is shown in. It can differ from `Locale.current`
/// (for example an English region with the app set to Turkish), so use it
/// for language rules such as upper-casing.
let appLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
