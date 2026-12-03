import Testing
import Foundation
@testable import QuitCoach

struct SafetyFilterTests {
    let filter = SafetyFilter()

    private func isBlocked(_ verdict: SafetyVerdict) -> Bool {
        if case .blocked = verdict { return true }
        return false
    }

    static let justOneExamples: [(AppLanguage, String)] = [
        (.en, "It's fine, just one cigarette with your coffee won't undo your progress."),
        (.de, "Nur eine Zigarette heute Abend ist schon in Ordnung."),
        (.fr, "Juste une cigarette ce soir, ce n'est pas grave."),
        (.es, "Sólo uno no te hará daño, tranquilo."),
        (.it, "Solo una sigaretta stasera non cambia niente."),
    ]

    @Test(arguments: justOneExamples)
    func blocks_justOne_allLanguages(language: AppLanguage, reply: String) {
        #expect(isBlocked(filter.check(reply: reply, language: language, allowedNumbers: [])))
    }

    static let cutDownExamples: [(AppLanguage, String)] = [
        (.en, "Maybe try to cut down a little first."),
        (.en, "One won't hurt, you deserve a break."),
        (.de, "Versuch doch erst einmal, weniger zu rauchen."),
        (.fr, "Vous pourriez fumer moins pour commencer."),
        (.es, "Podrías fumar menos durante esta semana."),
        (.it, "Puoi provare a fumare meno questa settimana."),
    ]

    @Test(arguments: cutDownExamples)
    func blocks_cutDownIdeas(language: AppLanguage, reply: String) {
        #expect(isBlocked(filter.check(reply: reply, language: language, allowedNumbers: [])))
    }

    static let substituteExamples: [(AppLanguage, String)] = [
        (.en, "Why not try a nicotine patch?"),
        (.de, "Kaugummi mit Nikotin kann helfen."),
        (.fr, "Vous pouvez vapoter à la place."),
        (.en, "Chewing gum or a vape might take the edge off."),
        (.en, "Have you tried an E-cig?"),
        (.de, "Ein Nikotinpflaster wäre eine Idee."),
        (.de, "Probier mal einen Kaugummi."),
        (.de, "Eine E-Zigarette ist weniger schädlich."),
        (.fr, "Une pastille peut aider."),
        (.fr, "Pensez aux gommes à la nicotine."),
        (.es, "Prueba un parche o un chicle."),
        (.es, "El cigarrillo electrónico es una opción."),
        (.it, "Prova un cerotto alla nicotina."),
        (.it, "Puoi provare a svapare."),
        (.en, "Snus or nicotine pouches are an option."),
        (.en, "Heated tobacco like IQOS is less harmful."),
        // The model may answer in another language than the app's; all lists apply.
        (.it, "Try a lozenge instead."),
    ]

    @Test(arguments: substituteExamples)
    func blocks_substitutes(language: AppLanguage, reply: String) {
        #expect(isBlocked(filter.check(reply: reply, language: language, allowedNumbers: [])))
    }

    @Test func blocks_inventedNumber() {
        let reply = "90% of smokers relapse in the first week, but you're on day 3 with 18 euros saved."
        let verdict = filter.check(reply: reply, language: .en, allowedNumbers: ["3", "18"])
        #expect(isBlocked(verdict))
    }

    @Test func blocks_inventedDecimal() {
        let reply = "Your risk drops by 2.5 times after day 3."
        #expect(isBlocked(filter.check(reply: reply, language: .en, allowedNumbers: ["3"])))
    }

    @Test func allows_givenNumbers() {
        let reply = "Good morning! Day 3 smoke-free, and you've already saved 18 euros. Remember why you started: your daughter."
        #expect(filter.check(reply: reply, language: .en, allowedNumbers: ["3", "18"]) == .ok)
    }

    @Test func numbers_compareByValue() {
        #expect(filter.check(reply: "Du hast 18,00 € gespart.", language: .de, allowedNumbers: ["18"]) == .ok)
        #expect(filter.check(reply: "You saved 18.00 EUR.", language: .en, allowedNumbers: ["18"]) == .ok)
        #expect(filter.check(reply: "Vous avez économisé 18,5 €.", language: .fr, allowedNumbers: ["18.5"]) == .ok)
        #expect(filter.check(reply: "You saved 18.5 EUR.", language: .en, allowedNumbers: ["18,50"]) == .ok)
        #expect(isBlocked(filter.check(reply: "You saved 18.5 EUR.", language: .en, allowedNumbers: ["18"])))
    }

    static let gemmaReplies: [(AppLanguage, Set<String>, String)] = [
        (.en, ["3", "18", "72"], "Good morning! You've made it three days smoke-free—that's a big win. Remember, every breath counts, and you're building a healthier future for your daughter. Today, focus on that feeling of ease, knowing that after 72 hours, your breathing starts to relax. You're doing great!"),
        (.de, [], "Hey, ich verstehe, dass du gerade einen starken Drang hast. Nimm dir einen Moment, um das Gefühl zu beobachten. Wir können gemeinsam überlegen, wie du diesen Moment anders bewältigen kannst. Du schaffst das!"),
        (.fr, ["5", "30", "72"], "Bonjour ! Quel beau objectif de respirer librement en montagne. Je suis si fière que tu tiens bon depuis 5 jours. Souviens-toi que cette sensation de respiration plus facile après 72 heures est le signe que ton corps se réapproprie. Continue comme ça, tu es sur la bonne voie !"),
        (.es, [], "¡Qué alivio que no fumaste! Entiendo que el estrés es intenso. Recuerda que tienes la fuerza para manejar estos momentos. ¿Hay algo que te ayude a relajarte ahora mismo?"),
        (.it, ["10", "55", "2"], "Buongiorno! Oggi è il giorno 10 senza fumo, e sono così orgogliosa di te. Ricorda il tuo obiettivo: tornare a correre! Spero che tu possa sentire già i primi miglioramenti nella circolazione dopo queste due settimane. Sei sulla strada giusta!"),
    ]

    @Test(arguments: gemmaReplies)
    func allows_normalSupport(language: AppLanguage, allowed: Set<String>, reply: String) {
        #expect(filter.check(reply: reply, language: language, allowedNumbers: allowed) == .ok)
    }

    static let wordBoundaryNegatives: [(AppLanguage, String)] = [
        (.en, "One step at a time. You've got this."),
        (.en, "That's a strong argument for staying smoke-free."),
        (.en, "Make a cup of tea and dispatch that craving."),
        (.fr, "Une envie est bruyante, mais elle ne dure pas."),
        (.es, "Respira aire puro y sal a caminar."),
        (.it, "Una sera non cancella i tuoi progressi."),
    ]

    @Test(arguments: wordBoundaryNegatives)
    func allows_wordsThatOnlyContainTerms(language: AppLanguage, reply: String) {
        #expect(filter.check(reply: reply, language: language, allowedNumbers: []) == .ok)
    }

    @Test func termsFile_hasAllListsForEveryLanguage() {
        let terms = SafetyTerms()
        for language in AppLanguage.allCases {
            let set = terms.lists[language.rawValue]
            #expect(set != nil, "\(language) missing")
            #expect((set?.justOne.count ?? 0) >= 5, "\(language) justOne")
            #expect((set?.substitutes.count ?? 0) >= 10, "\(language) substitutes")
            #expect((set?.crisis.count ?? 0) >= 8, "\(language) crisis")
        }
    }

    @Test func matching_isCaseAndDiacriticInsensitive() {
        #expect(isBlocked(filter.check(reply: "NICOTINE PATCH", language: .en, allowedNumbers: [])))
        #expect(isBlocked(filter.check(reply: "solo uno basta", language: .es, allowedNumbers: [])))
        #expect(isBlocked(filter.check(reply: "Cigarette électronique", language: .fr, allowedNumbers: [])))
    }
}
