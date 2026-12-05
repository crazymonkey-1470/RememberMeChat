import Foundation

/// Fact identity: the normalized key and its short id (section 6.5).
public enum Normalize {
    /// Lowercase, NFKD without combining marks, no leading "the user "/"user ",
    /// only letters, decimal digits and spaces, with spaces collapsed and trimmed.
    public static func factKey(_ text: String) -> String {
        let lowered = text.lowercased()
        let decomposed = lowered.decomposedStringWithCompatibilityMapping
        var stripped = String.UnicodeScalarView()
        for scalar in decomposed.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark: continue
            default: stripped.append(scalar)
            }
        }
        var s = String(stripped)
        for prefix in ["the user ", "user "] where s.hasPrefix(prefix) {
            s.removeFirst(prefix.count)
            break
        }
        var kept = String.UnicodeScalarView()
        for scalar in s.unicodeScalars {
            let category = scalar.properties.generalCategory
            switch category {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber:
                kept.append(scalar)
            default:
                if scalar == " " || scalar.properties.isWhitespace { kept.append(" ") }
            }
        }
        return String(kept).split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }

    /// "f_" + FNV-1a 32-bit hash of the key's UTF-8 bytes in lowercase base 36.
    public static func factId(forKey key: String) -> String {
        var hash: UInt32 = 0x811c9dc5
        for byte in key.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x01000193
        }
        return "f_" + String(hash, radix: 36, uppercase: false)
    }
}
