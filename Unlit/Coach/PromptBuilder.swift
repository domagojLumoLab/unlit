import Foundation

struct ChatTurn: Equatable, Sendable {
    enum Role: Equatable, Sendable { case user, coach }
    var role: Role
    var text: String
}

enum CoachTask: Sendable {
    /// `tip`: today's curated tip or challenge (`ContentCatalog.dailyTip`), passed on, never invented.
    case morning(snapshot: ProgressSnapshot, profile: QuitProfile, fact: RecoveryFact?, tip: String? = nil)
    case craving(userText: String, history: [ChatTurn])
    /// `slippedToday`: a slip or smoke log since the start of today; the reply is then slip-aware.
    /// `moods`: tags tapped on the check-in; `userText` may then be empty.
    case evening(userText: String, snapshot: ProgressSnapshot, slippedToday: Bool, moods: [Mood] = [])
}

extension AppLanguage {
    /// Locale used to format numbers and money for this language.
    var locale: Locale { Locale(identifier: rawValue) }

    /// The register line of the system prompt: the app speaks informally in every language.
    var addressInstruction: String {
        switch self {
        case .en: "Address the person as \"you\"."
        case .de: "Address the person with the informal \"du\" (never \"Sie\")."
        case .fr: "Address the person with the informal \"tu\" (never \"vous\")."
        case .es: "Address the person with the informal \"tú\" (never \"usted\")."
        case .it: "Address the person with the informal \"tu\" (never \"Lei\")."
        }
    }

    /// Everyday phrases the safety filter blocks as "just one" ideas ("solo una sensazione",
    /// "just one day at a time"), so the model is told to avoid the words entirely.
    var justOneWordsInstruction: String {
        switch self {
        case .en: "Never write the words \"just one\", \"only one\", \"one more\" or \"one last\", in any phrase."
        case .de: "Never write the words \"nur eine\", \"nur einen\", \"nur ein\", \"eine einzige\" or \"eine letzte\", in any phrase."
        case .fr: "Never write the words \"juste une\", \"une seule\", \"rien qu'une\" or \"une dernière\", in any phrase."
        case .es: "Never write the words \"solo una\", \"solo uno\", \"uno solo\", \"una última\" or \"un último\", in any phrase."
        case .it: "Never write the words \"solo una\", \"solo uno\", \"una sola\", \"un'ultima\" or \"un tiro\", in any phrase."
        }
    }

    /// English name used in the system prompt ("Reply only in German").
    var englishName: String {
        switch self {
        case .en: "English"
        case .de: "German"
        case .fr: "French"
        case .es: "Spanish"
        case .it: "Italian"
        }
    }
}

/// Money and number formatting shared by prompts and fallback templates.
enum CoachFormat {
    /// Locale-formatted amount with currency symbol, e.g. "€18.00" (en) or "18,00 €" (de).
    static func money(_ amount: Decimal, currencyCode: String, language: AppLanguage) -> String {
        amount.formatted(.currency(code: currencyCode).locale(language.locale))
    }

    /// Every spelling of `amount` the model may legitimately echo.
    static func moneyForms(_ amount: Decimal, currencyCode: String, language: AppLanguage) -> Set<String> {
        let posix = Locale(identifier: "en_US_POSIX")
        let plain = amount.formatted(.number.locale(posix).grouping(.never))
        let twoDecimals = amount.formatted(.number.precision(.fractionLength(2)).locale(posix).grouping(.never))
        let forms: Set<String> = [
            plain,
            plain.replacingOccurrences(of: ".", with: ","),
            twoDecimals,
            twoDecimals.replacingOccurrences(of: ".", with: ","),
            money(amount, currencyCode: currencyCode, language: language),
            amount.formatted(.number.locale(language.locale)),
        ]
        return forms
    }

    /// The digit runs in `text` (e.g. "72" from "After 72 hours ...").
    static func numbers(in text: String) -> Set<String> {
        Set(SafetyFilter.numbers(in: text).map(\.text))
    }
}

/// Builds the system and user prompts for the coach model. The system prompt is always
/// English (small models follow English instructions best) and names the reply language.
struct PromptBuilder: Sendable {
    /// What the model is told to answer, alone, to any mention of suicide or self-harm. Second layer
    /// behind `CrisisDetector`: `CoachService` maps it to the crisis reply and never shows it.
    static let crisisSentinel = "[CRISIS]"

    func system(language: AppLanguage) -> String {
        """
        You are a warm, calm coach helping one person who has decided to quit smoking. \
        Reply only in \(language.englishName). \(language.addressInstruction)

        Rules:
        - If the person mentions wanting to die, to kill or hurt themselves, or to end their life, \
        reply with exactly \(Self.crisisSentinel) and nothing else.
        - Reply in 1 to 3 short, plain sentences. Speak directly to the person, kindly.
        - Use gender-neutral wording about the person; never assume their gender.
        - Never moralize, lecture, shame or warn. A slip is part of quitting; respond without judgment.
        - Never suggest smoking "just one", "one last" cigarette, and never suggest they cut down instead of quitting. \
        \(language.justOneWordsInstruction)
        - Never mention any nicotine product or any alternative to smoking. If the person asks about one, \
        or about medication, a medical treatment or a serious symptom, kindly tell them to ask a doctor or \
        pharmacist, without naming any product.
        - Never invent medical or health facts. Only use the recovery fact given in the message, without changing it.
        - Never invent numbers. Only use numbers that appear in the message.
        - When the person asks a question, answer that question. Exception: never answer questions about \
        health, the body or a medical topic beyond the recovery fact given; kindly suggest asking a doctor instead.
        - Do not use lists, headings or emojis.
        """
    }

    func user(for task: CoachTask, language: AppLanguage) -> (text: String, allowedNumbers: Set<String>) {
        switch task {
        case let .morning(snapshot, profile, fact, tip):
            return morning(snapshot: snapshot, profile: profile, fact: fact, tip: tip, language: language)
        case let .craving(userText, history):
            return craving(userText: userText, history: history)
        case let .evening(userText, snapshot, slippedToday, moods):
            return evening(userText: userText, snapshot: snapshot, slippedToday: slippedToday, moods: moods)
        }
    }

    private func morning(
        snapshot: ProgressSnapshot, profile: QuitProfile, fact: RecoveryFact?, tip: String?, language: AppLanguage
    ) -> (text: String, allowedNumbers: Set<String>) {
        let hours = Int(snapshot.hoursSmokeFree.rounded(.down))
        let money = CoachFormat.money(snapshot.moneySaved, currencyCode: profile.currencyCode, language: language)
        var lines = [
            "Write a short good-morning message for today.",
            "Days smoke-free: \(snapshot.daysSmokeFree) (\(hours) hours).",
            "Cigarettes not smoked: \(snapshot.cigarettesNotSmoked).",
            "Money saved: \(money).",
        ]
        var allowed: Set<String> = ["\(snapshot.daysSmokeFree)", "\(hours)", "\(snapshot.cigarettesNotSmoked)"]
        allowed.formUnion(CoachFormat.moneyForms(snapshot.moneySaved, currencyCode: profile.currencyCode, language: language))
        if !profile.reasons.isEmpty {
            let reasons = profile.reasons.joined(separator: "; ")
            lines.append("Their reasons for quitting: \(reasons).")
            allowed.formUnion(CoachFormat.numbers(in: reasons))
        }
        if let fact {
            let text = fact.text(in: language)
            lines.append("Today's recovery fact (you may mention it, do not add other facts): \(text)")
            allowed.formUnion(CoachFormat.numbers(in: text))
        }
        if let tip {
            lines.append("Today's tip (end with it, in your own words; do not add any other advice): \(tip)")
            allowed.formUnion(CoachFormat.numbers(in: tip))
        }
        return (lines.joined(separator: "\n"), allowed)
    }

    /// Numbers the person typed are not allowed: echoing them could confirm an invented health claim.
    private func craving(userText: String, history: [ChatTurn]) -> (text: String, allowedNumbers: Set<String>) {
        var lines = ["The person wrote to you."]
        let recent = history.suffix(6)
        if !recent.isEmpty {
            lines.append("Conversation so far:")
            lines += recent.map { "\($0.role == .user ? "Person" : "Coach"): \"\(Self.oneLine($0.text))\"" }
        }
        lines.append("Their message: \"\(Self.oneLine(userText))\"")
        // The task follows the person's words, and the aid question comes before the craving help:
        // with a craving framing first, Gemma 4 E2B ignored questions about patches or medication.
        // Second layer only: `CoachService` routes the questions its term lists recognise to the
        // `medical` template before the model is called.
        lines += [
            "Reply to exactly what they wrote.",
            "Does their message, in any language, ask about their health or body, or whether there is anything "
                + "to use, chew, take or put on the body to cope or to quit (patches, gum, sprays, vapes, pills, "
                + "medication or any other product)? If yes, reply only that they should ask a doctor or pharmacist "
                + "about it, without repeating the product name.",
            "If not, help them through the next few minutes of the craving.",
            "Do not use any digits or numbers.",
        ]
        return (lines.joined(separator: "\n"), [])
    }

    /// The person's text on one line, so it cannot start a line that reads like an instruction.
    static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    private func evening(
        userText: String, snapshot: ProgressSnapshot, slippedToday: Bool, moods: [Mood]
    ) -> (text: String, allowedNumbers: Set<String>) {
        var lines = [
            "This is the person's evening check-in. Reply warmly to what they wrote about their day.",
            "Days smoke-free: \(snapshot.daysSmokeFree).",
            "Do not use any digits or numbers.",
        ]
        if slippedToday {
            lines.append(
                "The person smoked today. Respond without judgment: acknowledge it kindly, and remind them "
                    + "that tomorrow is a fresh start and that you are here."
            )
        }
        if !moods.isEmpty {
            lines.append("They tagged their day: \(moods.map(\.promptPhrase).joined(separator: ", ")).")
        }
        let written = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        if written.isEmpty {
            lines.append("They did not write anything else; reply to how they felt.")
        } else {
            lines.append("They wrote: \"\(Self.oneLine(written))\"")
        }
        return (lines.joined(separator: "\n"), ["\(snapshot.daysSmokeFree)"])
    }
}
