import Foundation

/// Looks up a user-facing string. The English text is the key, so a run
/// without a bundle (`swift run`) still shows readable text.
func tr(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}
