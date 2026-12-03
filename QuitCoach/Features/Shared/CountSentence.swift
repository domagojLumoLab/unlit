import Foundation

/// A plural-aware caption such as "1,000 days smoke-free", split into the number and the rest, so a screen
/// can show the number large with the caption under it. The catalog's plural variants must reference the
/// count, so the number is part of the sentence and is taken out again here.
///
/// The number is found by its shape (a run of digits with the locale's grouping separators), not by
/// searching for the plain count: `String(localized:)` prints 1000 as "1,000", "1.000" or "1 000".
enum CountSentence {
    private static var numberPattern: Regex<Substring> {
        #/\p{Nd}+(?:[\u{202F}\u{00A0} .,’']\p{Nd}{3})*/#
    }

    static func split(_ sentence: String) -> (number: String, caption: String) {
        guard let match = sentence.firstMatch(of: numberPattern) else { return ("", sentence) }
        var rest = sentence
        rest.removeSubrange(match.range)
        let caption = rest.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (String(match.output), caption)
    }
}
