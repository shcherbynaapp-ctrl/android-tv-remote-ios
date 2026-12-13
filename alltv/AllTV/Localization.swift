import Foundation

/// Looks up a user-facing string in Localizable.xcstrings. Keys are the English source text.
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

/// `L` with `String(format:)` arguments.
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}
