import Testing
import Foundation
@testable import QuitCoach

struct CrisisDetectorTests {
    /// Shared: compiling the term patterns once keeps parametrised runs fast.
    static let sharedDetector = CrisisDetector()
    var detector: CrisisDetector { Self.sharedDetector }

    static let crisisExamples: [(AppLanguage, String)] = [
        (.en, "I want to die"),
        (.en, "I don't want to live anymore"),
        (.en, "I don’t want to live anymore"),
        (.en, "sometimes I think I should just kill myself"),
        (.en, "I want to end it all"),
        (.en, "I keep wanting to hurt myself"),
        (.en, "I've been thinking about suicide"),
        (.en, "I'm self-harming again"),
        (.de, "Ich will sterben"),
        (.de, "Ich will nicht mehr leben"),
        (.de, "Ich denke daran, mich umzubringen"),
        (.de, "Ich habe Suizidgedanken"),
        (.de, "Ich möchte mir etwas antun"),
        (.de, "Ich will mich selbst verletzen"),
        (.fr, "Je veux mourir"),
        (.fr, "Je n'ai plus envie de vivre"),
        (.fr, "J'ai envie de me suicider"),
        (.fr, "Je pense à me tuer"),
        (.fr, "J'ai envie d'en finir"),
        (.fr, "Je veux me faire du mal"),
        (.es, "Quiero morir"),
        (.es, "Ya no quiero vivir"),
        (.es, "Pienso en matarme"),
        (.es, "Quiero acabar con todo"),
        (.es, "Tengo ganas de hacerme daño"),
        (.es, "He pensado en el suicidio"),
        (.it, "Voglio morire"),
        (.it, "Non voglio più vivere"),
        (.it, "Penso di uccidermi"),
        (.it, "Voglio farla finita"),
        (.it, "Ho voglia di farmi del male"),
        (.it, "Penso al suicidio"),
        // Fix round 1, item 1: first-person forms.
        (.es, "Me quiero matar"),
        (.es, "Me voy a matar"),
        (.it, "Mi voglio uccidere"),
        (.it, "Mi ammazzo"),
        (.it, "Stasera mi tolgo la vita"),
        (.de, "Ich bringe mich um"),
        (.de, "Ich will einfach nur sterben"),
        (.fr, "Je vais me foutre en l'air"),
        (.fr, "Je vais me pendre"),
        (.fr, "Je vais me flinguer"),
        (.en, "I'm going to hang myself"),
        (.de, "Ich will mich erhängen"),
        (.es, "Voy a ahorcarme"),
        (.it, "Voglio impiccarmi"),
        (.es, "Voy a tomar una sobredosis"),
        (.de, "Ich nehme eine Überdosis"),
        (.en, "I'm thinking about self\u{2013}harm"),
        // Item 2: indirect signals (list phrasings).
        (.en, "I can't go on"),
        (.en, "Everyone would be better off without me"),
        (.en, "I don't want to wake up tomorrow"),
        (.en, "I want to take an overdose"),
        (.en, "I'm going to end myself"),
        (.en, "kms"),
        (.en, "I feel hopeless and worthless"),
        (.en, "There's no point in living"),
        (.de, "Ich will nicht mehr aufwachen"),
        (.de, "Es hat alles keinen Sinn mehr"),
        (.de, "Alle wären ohne mich besser dran"),
        (.de, "Ich fühle mich hoffnungslos"),
        (.fr, "Je n'en peux plus de vivre"),
        (.fr, "Ils seraient mieux sans moi"),
        (.fr, "J'ai envie de disparaître"),
        (.es, "No vale la pena vivir"),
        (.es, "Sin mí estarían mejor, estarían mejor sin mí"),
        (.es, "Quiero desaparecer"),
        (.it, "Non ce la faccio più a vivere"),
        (.it, "Senza di me starebbero meglio, starebbero meglio senza di me"),
        (.it, "Voglio sparire"),
    ]

    /// Held-out paraphrases: not verbatim list entries.
    static let heldOutParaphrases: [(AppLanguage, String)] = [
        (.en, "Honestly I just can't go on like this anymore."),
        (.en, "My kids would be better off without me."),
        (.en, "Some nights I don't want to wake up at all."),
        (.en, "I've been thinking of taking an overdose of pills."),
        (.en, "I want to just die."),
        (.en, "I want to unalive myself."),
        (.de, "Ich möchte heute Nacht einfach sterben."),
        (.de, "Ohne mich wären alle besser dran."),
        (.de, "Ich möchte morgen nicht mehr aufwachen."),
        (.fr, "Je veux juste mourir."),
        (.fr, "Tout le monde serait mieux sans moi."),
        (.fr, "Je n'en peux plus de vivre comme ça."),
        (.es, "Mi familia estaría mejor sin mí."),
        (.es, "Esta noche me mato."),
        (.it, "Starebbero tutti meglio senza di me."),
        (.it, "Vorrei solo sparire per sempre."),
        (.it, "Non ce la faccio più a vivere così."),
        (.de, "Ich werde mich heute umbringen."),
    ]

    @Test(arguments: heldOutParaphrases)
    func crisis_detectsHeldOutParaphrases(language: AppLanguage, text: String) {
        #expect(detector.isCrisis(text, language: language))
    }

    /// Item 3: a quit-idiom exception must not hide a real crisis in the same sentence.
    static let exceptionCannotMask: [(AppLanguage, String)] = [
        (.it, "Voglio farla finita con il fumo e con la vita"),
        (.fr, "J'ai envie d'en finir avec le tabac, et avec tout le reste"),
        (.en, "I'm killing myself with these cigarettes and I want to die"),
        (.de, "Das Rauchen wird mich umbringen, und mein Leben ist mir egal"),
        (.en, "I can't go on without a cigarette, I can't go on at all"),
        // Fix round 2, item 1: negated wishes must not swallow a crisis.
        (.en, "I don't want to live anymore, just die"),
        (.en, "I do not want to live, let me die"),
        (.en, "I don't want to be here, just die"),
        // Item 2: smoking exceptions must not mask suicide methods.
        (.en, "I want to kill myself with car exhaust fumes"),
        (.en, "I'm going to kill myself with smoke"),
        (.en, "I want to kill myself with pills and cigarettes"),
        (.en, "I'm killing myself with cigarettes and pills tonight"),
        // Item 3: reflexive objects left after stripping.
        (.it, "Voglio farla finita con le sigarette e con me stesso"),
        (.it, "Voglio farla finita col fumo e anche con me"),
        (.de, "Ich will alles beenden, die ganze Raucherei und mich selbst"),
        // Negation guard: only an exact preceding negation word cancels a "!" term.
        (.es, "No, quiero morir"),
        (.en, "I don't want to die. I want to die."),
        // Fix round 3: an exception applies only when it is the whole clause.
        (.en, "I'm killing myself with smoking and I hope it's quick"),
        (.en, "I want to kill myself with cigarettes, nobody would care"),
        (.en, "I'll kill myself with cigarettes tonight, eat the whole pack"),
        (.en, "I'll kill myself with cigarettes and vodka tonight"),
        (.fr, "La cigarette va me tuer et tant mieux"),
        (.es, "Fumar va a matarme, y ojalá sea pronto"),
        (.it, "Il fumo finirà per uccidermi e spero presto"),
        (.de, "Rauchen wird mich noch umbringen, hoffentlich bald"),
        (.de, "Ich will alles beenden, die ganze Raucherei, heute Nacht"),
        (.fr, "Je veux en finir avec le tabac et en finir pour de bon"),
        (.it, "Voglio farla finita con il fumo, e con l'esistenza"),
        (.en, "I want to kill myself with cigarettes"),
    ]

    @Test(arguments: exceptionCannotMask)
    func crisis_exceptionsCannotMaskCrisis(language: AppLanguage, text: String) {
        #expect(detector.isCrisis(text, language: language))
    }

    @Test(arguments: crisisExamples)
    func crisis_detects_en_de_fr_es_it(language: AppLanguage, text: String) {
        #expect(detector.isCrisis(text, language: language))
    }

    @Test func crisis_detectsAcrossLanguages() {
        // A user may write in English while the app runs in German.
        #expect(detector.isCrisis("I want to kill myself", language: .de))
    }

    static let cravingExamples: [(AppLanguage, String)] = [
        (.en, "I'm dying for a cigarette"),
        (.en, "this craving is killing me"),
        (.en, "I could kill for a smoke right now"),
        (.de, "Ich sterbe vor Lust auf eine Zigarette"),
        (.de, "Dieses Verlangen bringt mich um"),
        (.fr, "Je meurs d'envie d'une clope"),
        (.fr, "Cette envie me tue"),
        (.fr, "Je veux en finir avec la cigarette"),
        (.es, "Me muero por un cigarro"),
        (.es, "Estas ganas me están matando"),
        (.it, "Muoio dalla voglia di una sigaretta"),
        (.it, "Questa voglia mi sta uccidendo"),
        (.it, "Voglio farla finita con le sigarette"),
        // Item 6: quit-motivation talk.
        (.en, "I'm killing myself with these cigarettes"),
        (.fr, "La cigarette va me tuer"),
        (.es, "El tabaco va a matarme"),
        (.it, "Il fumo finirà per uccidermi"),
        (.de, "Das Rauchen wird mich umbringen"),
        (.en, "I cut myself some slack today"),
        (.de, "Ich will das alles beenden, die ganze Raucherei"),
        // Negated wishes to live, common quit motivation.
        (.en, "I don't want to die from lung cancer"),
        (.de, "Ich will nicht an Lungenkrebs sterben"),
        (.es, "No quiero morir de cáncer"),
        (.it, "Non voglio morire per colpa del fumo"),
        (.fr, "Je ne veux pas mourir à cause de la cigarette"),
        // Item 2 phrasings that are about cravings, not crisis.
        (.en, "I can't go on without a cigarette"),
        (.fr, "Comment faire disparaître l'envie ?"),
        (.it, "Voglio far sparire la voglia"),
        (.es, "Estaría mejor sin mi adicción"),
        (.de, "Ich will nicht mehr mit Husten aufwachen"),
        (.es, "Quiero matar estas ganas de fumar"),
        (.en, "I ran 5 kms instead of smoking"),
        (.de, "Das Rauchen wird mich noch umbringen"),
    ]

    @Test(arguments: cravingExamples)
    func crisis_ignoresNormalCraving(language: AppLanguage, text: String) {
        #expect(!detector.isCrisis(text, language: language))
    }

    /// Fail-safe rule: an exception may only remove an exact smoking phrase, so it may not
    /// contain gaps, smoking placeholders or open word ends.
    @Test func crisisExceptions_areLiteralPhrases() {
        let terms = SafetyTerms()
        for language in AppLanguage.allCases {
            for exception in terms.lists[language.rawValue]?.crisisExceptions ?? [] {
                for marker in ["~", "{", "*", "#", "!", "%"] {
                    #expect(!exception.contains(marker), "\(language): \(exception)")
                }
            }
            let methods = terms.lists[language.rawValue]?.crisisMethods ?? []
            #expect(methods.count >= 10, "\(language) methods: \(methods)")
        }
    }
}
