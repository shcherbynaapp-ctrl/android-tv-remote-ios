import Foundation

/// Looks up a user-facing string in Localizable.xcstrings. Keys are the Russian source text.
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}
