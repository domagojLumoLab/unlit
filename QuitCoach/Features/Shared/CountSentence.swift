import Foundation

/// A plural-aware caption such as "3 days smoke-free", split into the number and the rest, so a screen
/// can show the number large with the caption under it. The catalog's plural variants must reference
/// the count, so the number is part of the sentence and is taken out again here.
enum CountSentence {
    static func split(_ sentence: String, count: Int) -> (number: String, caption: String) {
        let number = String(count)
        guard let range = sentence.range(of: number) else { return (number, sentence) }
        var rest = sentence
        rest.removeSubrange(range)
        let caption = rest.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (number, caption)
    }
}
