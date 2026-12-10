import Foundation

/// A one-tap tag for the evening check-in, for days when typing is too much. Saved with the entry.
enum Mood: String, CaseIterable, Codable, Sendable, Identifiable {
    case calm, proud, stressed, anxious, tired, bored, irritable, cravings

    var id: Self { self }

    /// The chip's label.
    var title: String {
        switch self {
        case .calm: String(localized: "Calm")
        case .proud: String(localized: "Proud")
        case .stressed: String(localized: "Stressed")
        case .anxious: String(localized: "Anxious")
        case .tired: String(localized: "Tired")
        case .bored: String(localized: "Bored")
        case .irritable: String(localized: "Irritable")
        case .cravings: String(localized: "Had cravings")
        }
    }

    /// English words for the coach prompt (prompts are written in English for every language).
    var promptPhrase: String {
        switch self {
        case .cravings: "had cravings"
        default: rawValue
        }
    }

    /// Moods in catalog order, whatever order they were tapped in.
    static func ordered(_ moods: some Sequence<Mood>) -> [Mood] {
        let set = Set(moods)
        return allCases.filter(set.contains)
    }
}
