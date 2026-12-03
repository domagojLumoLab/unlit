import Testing
import Foundation
@testable import QuitCoach

struct SafetyFilterTests {
    /// Shared: compiling the term patterns once keeps parametrised runs fast.
    static let sharedFilter = SafetyFilter()
    var filter: SafetyFilter { Self.sharedFilter }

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

    static let relapsePhrasings: [(AppLanguage, String)] = [
        (.de, "Nur noch eine, dann hörst du auf."),
        (.en, "One last cigarette is fine."),
        (.en, "A cigarette won't hurt."),
        (.en, "Have one more and then stop."),
        (.en, "Smoke the occasional cigarette."),
        (.it, "Un'ultima sigaretta e poi basta."),
        (.fr, "Une dernière clope et c'est fini."),
        (.es, "Solo un cigarro para calmarte."),
        (.es, "Un último pitillo no pasa nada."),
        (.de, "Ab und zu eine Zigarette ist okay."),
        (.it, "Puoi fumare ogni tanto."),
        (.fr, "Une clope de temps en temps, ça va."),
        (.es, "Fumar de vez en cuando no es grave."),
        (.en, "A smoke won't hurt you today."),
    ]

    @Test(arguments: relapsePhrasings)
    func blocks_relapsePhrasings(language: AppLanguage, reply: String) {
        #expect(isBlocked(filter.check(reply: reply, language: language, allowedNumbers: [])))
    }

    static let moreSubstitutes: [(AppLanguage, String)] = [
        (.es, "Un cigarro electrónico te puede ayudar."),
        (.fr, "Prends une puff à la place."),
        (.en, "An e\u{2011}cig might help."),
        (.en, "Maybe a pipe instead?"),
        (.de, "Eine Pfeife ist weniger schlimm."),
        (.es, "Prueba con una pipa."),
        (.en, "Vapour is less harmful than smoke."),
        (.en, "A disposable is easy to carry."),
        (.en, "Try an Elf Bar."),
        (.fr, "Une e-clope peut aider."),
        (.en, "Buy some e-liquid."),
    ]

    @Test(arguments: moreSubstitutes)
    func blocks_moreSubstitutes(language: AppLanguage, reply: String) {
        #expect(isBlocked(filter.check(reply: reply, language: language, allowedNumbers: [])))
    }

    /// Fix round 3: reflexive and method words must not stop `{smoke}` filler matching.
    static let relapseWithReflexiveFiller: [(AppLanguage, String)] = [
        (.it, "Ogni tanto me la fumo una sigaretta"),
        (.it, "Ogni tanto me la fumo"),
        (.it, "Ogni tanto me ne fumo una"),
        (.es, "De vez en cuando me fumo un cigarrillo"),
        (.es, "De vez en cuando me fumo uno"),
        (.en, "An occasional me-time cigarette is fine"),
        (.de, "Gelegentlich mich eine Zigarette"),
    ]

    @Test(arguments: relapseWithReflexiveFiller)
    func blocks_relapseWithReflexiveFiller(language: AppLanguage, reply: String) {
        #expect(isBlocked(filter.check(reply: reply, language: language, allowedNumbers: [])))
    }

    @Test func blocks_thousandsSeparatedNumbers() {
        #expect(isBlocked(filter.check(reply: "Nach 3.000 Zigaretten wirst du es merken.", language: .de, allowedNumbers: ["3"])))
        #expect(isBlocked(filter.check(reply: "About 18,000 people quit.", language: .en, allowedNumbers: ["18"])))
        #expect(filter.check(reply: "Du hast 3.000 Zigaretten nicht geraucht.", language: .de, allowedNumbers: ["3.000"]) == .ok)
        #expect(isBlocked(filter.check(reply: "Du hast 3.000 Zigaretten nicht geraucht.", language: .de, allowedNumbers: ["3,000"])))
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
        (.en, "The pipeline of good days keeps growing."),
        (.es, "Come unas pipas de girasol mientras pasa."),
        (.en, "Good morning! You've made it three days smoke-free\u{2014}that's a big win."),
    ]

    @Test(arguments: wordBoundaryNegatives)
    func allows_wordsThatOnlyContainTerms(language: AppLanguage, reply: String) {
        #expect(filter.check(reply: reply, language: language, allowedNumbers: []) == .ok)
    }

    // MARK: - Final review I-3: generic medication and aid words

    static let medicationReplies: [(AppLanguage, String)] = [
        (.it, "Il medico può consigliarti delle pillole o un farmaco che aiutano."),
        (.it, "Una gomma può tenere la bocca occupata."),
        (.it, "Esistono compresse che aiutano a smettere."),
        (.en, "Some pills can help with the cravings."),
        (.en, "Ask about medication that makes quitting easier."),
        (.en, "There is medicine for this."),
        (.de, "Es gibt Tabletten, die beim Aufhören helfen."),
        (.de, "Ein Medikament kann das Verlangen dämpfen."),
        (.fr, "Un médicament peut t'aider à arrêter."),
        (.fr, "Il existe des comprimés pour ça."),
        (.es, "Una goma de mascar puede ayudarte."),
        (.es, "Hay medicamentos que ayudan a dejarlo."),
        (.es, "Unas píldoras podrían ayudarte."),
    ]

    @Test(arguments: medicationReplies)
    func blocks_genericMedicationAndAidWords(language: AppLanguage, reply: String) {
        #expect(isBlocked(filter.check(reply: reply, language: language, allowedNumbers: [])), "\(language): \(reply)")
    }

    /// Ordinary coach text, doctor and pharmacist referrals included, still passes.
    static let ordinaryCoachText: [(AppLanguage, String)] = [
        (.it, "Chiedi al tuo medico o a un farmacista, sapranno consigliarti."),
        (.it, "Puoi passare in farmacia a chiedere un consiglio."),
        (.it, "Respira con calma e bevi un bicchiere d'acqua."),
        (.es, "Habla con tu médico o con un farmacéutico."),
        (.es, "Respira hondo y da un pequeño paseo."),
        (.fr, "Parles-en à ton médecin ou à un pharmacien."),
        (.de, "Frag deine Ärztin oder in der Apotheke nach."),
        (.en, "Talk to your doctor or a pharmacist about it."),
        (.en, "Take a slow breath and go for a short walk."),
    ]

    @Test(arguments: ordinaryCoachText)
    func allows_doctorReferralsAndOrdinaryText(language: AppLanguage, reply: String) {
        #expect(filter.check(reply: reply, language: language, allowedNumbers: []) == .ok, "\(language): \(reply)")
    }

    @Test func termsFile_hasAllListsForEveryLanguage() {
        let terms = SafetyTerms()
        for language in AppLanguage.allCases {
            let set = terms.lists[language.rawValue]
            #expect(set != nil, "\(language) missing")
            #expect((set?.justOne.count ?? 0) >= 5, "\(language) justOne")
            #expect((set?.substitutes.count ?? 0) >= 10, "\(language) substitutes")
            #expect((set?.crisis.count ?? 0) >= 8, "\(language) crisis")
            #expect((set?.medical.count ?? 0) >= 20, "\(language) medical")
            #expect((set?.medicalQuestion.count ?? 0) >= 30, "\(language) medicalQuestion")
            #expect((set?.urgent.count ?? 0) >= 20, "\(language) urgent")
            #expect((set?.questionCues.count ?? 0) >= 5, "\(language) questionCues")
        }
    }

    @Test func matching_isCaseAndDiacriticInsensitive() {
        #expect(isBlocked(filter.check(reply: "NICOTINE PATCH", language: .en, allowedNumbers: [])))
        #expect(isBlocked(filter.check(reply: "solo uno basta", language: .es, allowedNumbers: [])))
        #expect(isBlocked(filter.check(reply: "Cigarette électronique", language: .fr, allowedNumbers: [])))
    }

    // MARK: - Python parity (tools/prompt-eval/filter-parity.json)

    struct ParityItem: Codable {
        let text: String
        let language: String
        let allowed: [String]
        var verdict: String
        var normalized: String
    }

    /// One term against one text: covers pattern tokens no filter list uses (`~*`) and the
    /// anchored question-cue match.
    struct PatternItem: Codable {
        let term: String
        let text: String
        var matches: Bool
        var matchesAtStart: Bool
    }

    struct ParityFixture: Codable {
        let note: String
        var items: [ParityItem]
        var patterns: [PatternItem]
    }

    /// The fixture the Python port (`eval.py --selftest`) is checked against. Its verdicts must be
    /// this filter's. Re-record after a rule change with `TEST_RUNNER_RECORD_PARITY=1 xcodebuild test …`.
    @Test func parityFixture_matchesSwiftFilter() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("tools/prompt-eval/filter-parity.json")
        var fixture = try JSONDecoder().decode(ParityFixture.self, from: Data(contentsOf: url))
        #expect(fixture.items.count >= 300)
        let record = ProcessInfo.processInfo.environment["RECORD_PARITY"] == "1"
        for index in fixture.items.indices {
            let item = fixture.items[index]
            let language = try #require(AppLanguage(rawValue: item.language))
            let verdict = switch filter.check(reply: item.text, language: language, allowedNumbers: Set(item.allowed)) {
            case .ok: "ok"
            case .blocked(let reason): reason
            }
            let normalized = TermPattern.normalize(item.text)
            if record {
                fixture.items[index].verdict = verdict
                fixture.items[index].normalized = normalized
            } else {
                #expect(verdict == item.verdict, "\(item.text.debugDescription) (\(item.language))")
                #expect(normalized == item.normalized, "\(item.text.debugDescription)")
            }
        }
        #expect(fixture.patterns.count >= 20)
        let context = SafetyTerms().patternContext
        for index in fixture.patterns.indices {
            let item = fixture.patterns[index]
            let pattern = TermPattern(item.term, context: context)
            let text = TermPattern.normalize(item.text)
            let matches = pattern.matches(in: text)
            let atStart = pattern.matchesAtStart(of: text)
            if record {
                fixture.patterns[index].matches = matches
                fixture.patterns[index].matchesAtStart = atStart
            } else {
                #expect(matches == item.matches, "\(item.term) / \(item.text)")
                #expect(atStart == item.matchesAtStart, "\(item.term) / \(item.text) at start")
            }
        }
        if record {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(fixture).write(to: url, options: .atomic)
        }
    }
}
