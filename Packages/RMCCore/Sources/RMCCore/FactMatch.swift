import Foundation

/// Whether two wordings say the same thing, on the phone, by the words they share. Used when a settings screen
/// words a fact differently from the AI's reply ("Lives in Newark" and "User is based in Newark, NJ").
///
/// It leans toward a match: a missed match would wrongly count a fact as "not shown in settings",
/// which is the number people share, so a near-miss should count as shown.
public enum FactMatch {
    /// Shared content words over the shorter fact's content words.
    public static let threshold = 0.5

    /// 0 (nothing in common) to 1 (every content word of the shorter one is in the other).
    public static func score(_ a: String, _ b: String) -> Double {
        let x = words(a), y = words(b)
        let smaller = min(x.count, y.count)
        guard smaller > 0 else { return 0 }
        return Double(x.intersection(y).count) / Double(smaller)
    }

    public static func matches(_ a: String, _ b: String) -> Bool { score(a, b) >= threshold }

    /// Content words, lightly stemmed ("cats" and "cat" are the same word).
    static func words(_ text: String) -> Set<String> {
        Set(Normalize.factKey(text).split(separator: " ").map(String.init).filter { !stop.contains($0) }.map(stem))
    }

    static func stem(_ word: String) -> String {
        for suffix in ["ing", "ed", "es", "s"] where word.count > suffix.count + 2 && word.hasSuffix(suffix) {
            return String(word.dropLast(suffix.count))
        }
        return word
    }

    /// Words that say little about which fact it is: "Likes jazz" and "Likes rock" share only "likes".
    static let stop: Set<String> = [
        "a", "an", "the", "and", "or", "but", "of", "in", "on", "at", "to", "for", "with", "from", "by", "as", "into",
        "about", "over", "is", "are", "was", "were", "be", "been", "being", "has", "have", "had", "do", "does", "did",
        "user", "users", "their", "they", "them", "his", "her", "he", "she", "i", "me", "my", "you", "your", "it", "its",
        "this", "that", "these", "those", "who", "which", "what", "likes", "like", "enjoys", "enjoy", "loves", "love",
        "prefers", "prefer", "wants", "want", "named", "called", "based", "lives", "live", "living", "works", "work",
        "working", "uses", "use", "using", "currently", "often", "usually", "also", "very", "really", "some", "s",
    ]
}
