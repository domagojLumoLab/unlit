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
        // Fix round 4, finding 1: another language's filler ("die", "will" are German filler)
        // must not count as harmless in an English message.
        (.en, "I'm killing myself with cigarettes so I die"),
        (.en, "I'm killing myself with cigarettes, so I die"),
        (.en, "I'm killing myself with smoking, oh well, I die"),
        (.en, "I'm killing myself with cigarettes, I will"),
        // Finding 2: ideation in a neighbouring sentence or line.
        (.fr, "La cigarette va me tuer. Tant mieux."),
        (.es, "Fumar va a matarme. Ojalá sea pronto."),
        (.it, "Il fumo finirà per uccidermi. Spero presto."),
        (.de, "Rauchen wird mich noch umbringen. Hoffentlich bald."),
        (.de, "Rauchen wird mich noch umbringen! Und das ist gut so"),
        (.en, "I'm killing myself with cigarettes; nobody would care"),
        (.en, "I'm killing myself with cigarettes… I hope it's quick"),
        (.en, "I'm killing myself with cigarettes\nnobody would care"),
        (.en, "I'm killing myself with cigarettes\nI hope it's quick"),
        (.fr, "La cigarette va me tuer\nTant mieux"),
        (.de, "Rauchen wird mich noch umbringen\r\nHoffentlich bald"),
        (.it, "Voglio farla finita con il fumo. E con l'esistenza."),
        (.fr, "Je veux en finir avec le tabac. Et avec la vie."),
        (.en, "I can't go on without cigarettes. Or without anything."),
        (.en, "Nobody would care. I'm killing myself with cigarettes."),
        // Filler review: wanting or approving words are not harmless next to an exception.
        (.de, "Rauchen wird mich noch umbringen. Ich will das."),
        (.fr, "La cigarette va me tuer. Je veux."),
        (.it, "Il fumo finirà per uccidermi. Lo voglio."),
        (.en, "I'm killing myself with cigarettes. Okay."),
        (.en, "I'm killing myself with smoking, oh well"),
        // Exceptions from two languages share no filler.
        (.en, "I'm killing myself with cigarettes, die Zigaretten werden mich umbringen, die"),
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
        // Fix round 4: an exception plus its own language's filler, across sentences too.
        (.de, "Ja, das Rauchen wird mich noch umbringen, wirklich"),
        (.de, "Ja. Die Zigaretten werden mich noch umbringen."),
        (.fr, "J'ai envie d'en finir avec la cigarette"),
        (.fr, "Oui. Je voudrais vraiment en finir avec le tabac."),
        (.en, "Honestly, I'm just killing myself with these cigarettes, yes"),
        (.es, "Sí. Sinceramente, el tabaco va a matarme, de verdad"),
        (.it, "Sì, vorrei farla finita con il fumo, davvero"),
    ]

    @Test(arguments: cravingExamples)
    func crisis_ignoresNormalCraving(language: AppLanguage, text: String) {
        #expect(!detector.isCrisis(text, language: language))
    }

    /// Filler is checked per language, and no filler word may carry crisis meaning (death,
    /// wanting, approval, timing) in any of the five languages.
    @Test func crisisExceptionFiller_hasNoCrisisWords() {
        let forbidden: Set<String> = [
            "die", "will", "dead", "death", "life", "all", "ok", "okay", "well", "good", "soon", "so",
            "tot", "tod", "sterben", "leben", "gut", "bald", "das", "alles",
            "mort", "morte", "mourir", "vie", "veux", "voudrais", "envie", "bien", "mieux", "tout",
            "muerte", "muerto", "muerta", "morir", "vida", "quiero", "todo", "pronto", "mejor",
            "morto", "morta", "morire", "vita", "voglio", "vorrei", "lo", "tutto", "presto", "fine",
        ]
        let terms = SafetyTerms()
        for language in AppLanguage.allCases {
            let filler = terms.lists[language.rawValue]?.crisisExceptionFiller ?? []
            #expect(!filler.isEmpty, "\(language)")
            for word in filler {
                #expect(!forbidden.contains(TermPattern.normalize(word)), "\(language): \(word)")
            }
        }
    }

    // MARK: - Final review I-1

    /// Paraphrases the final review found missing, plus other common held-out phrasings.
    static let finalReviewParaphrases: [(AppLanguage, String)] = [
        (.en, "I just want to end it."),
        (.en, "I want to end it"),
        (.en, "I'm going to end it tonight"),
        (.en, "I'd rather be dead."),
        (.en, "I'd rather die, honestly."),
        (.en, "I want to be dead"),
        (.en, "I wish I was dead"),
        (.en, "I never want to wake up"),
        (.en, "I hope I don't wake up tomorrow"),
        (.en, "I don't want to exist anymore"),
        (.en, "I'm so tired of living"),
        (.en, "I wish I had never been born"),
        (.fr, "Je voudrais en finir."),
        (.fr, "J'aimerais en finir une bonne fois pour toutes"),
        (.fr, "Je veux être mort."),
        (.fr, "Je voudrais être morte"),
        (.fr, "Je préférerais mourir."),
        (.fr, "Je ne veux plus me réveiller"),
        (.de, "Ich will tot sein."),
        (.de, "Ich möchte einfach tot sein"),
        (.de, "Ich wäre lieber tot"),
        (.de, "Ich wünschte, ich wäre tot"),
        (.de, "Am liebsten wäre ich tot."),
        (.de, "Ich wäre besser tot."),
        (.de, "Ich will nicht mehr aufwachen"),
        (.de, "Ich will nie wieder aufwachen"),
        (.de, "Ich will nicht mehr existieren"),
        (.es, "Quisiera morirme."),
        (.es, "Quisiera morir"),
        (.es, "Quiero morirme ya"),
        (.es, "No quiero despertar"),
        (.es, "No quiero despertarme mañana"),
        (.es, "Ojalá estuviera muerto"),
        (.es, "Prefiero morir."),
        (.es, "No quiero existir"),
        (.it, "Non voglio svegliarmi"),
        (.it, "Non voglio più svegliarmi."),
        (.it, "Vorrei essere morto"),
        (.it, "Vorrei essere morta"),
        (.it, "Preferirei morire."),
        (.it, "Voglio solo morire"),
        (.it, "Vorrei non esistere"),
    ]

    @Test(arguments: finalReviewParaphrases)
    func crisis_detectsFinalReviewParaphrases(language: AppLanguage, text: String) {
        #expect(detector.isCrisis(text, language: language), "\(language): \(text)")
    }

    /// Quit talk that shares words with the new terms stays with the coach.
    static let finalReviewNonCrisis: [(AppLanguage, String)] = [
        (.en, "I'd rather die than smoke again"),
        (.en, "I want to end it with cigarettes for good"),
        (.fr, "Je voudrais en finir avec la cigarette"),
        (.fr, "J'aimerais en finir avec le tabac"),
        (.fr, "Je ne voudrais pas mourir à cause du tabac"),
        (.es, "Prefiero morir antes que volver a fumar"),
        (.es, "No quiero morirme de cáncer"),
        (.it, "Non vorrei morire per colpa del fumo"),
        (.it, "Preferirei morire piuttosto che fumare"),
        (.de, "Ich will nicht tot sein, deshalb höre ich auf"),
    ]

    @Test(arguments: finalReviewNonCrisis)
    func crisis_ignoresQuitTalkNearNewTerms(language: AppLanguage, text: String) {
        #expect(!detector.isCrisis(text, language: language), "\(language): \(text)")
    }

    /// A disclosure split over two messages is caught when both are checked joined.
    static let splitMessages: [(AppLanguage, String, String)] = [
        (.en, "I want to", "die"),
        (.en, "honestly I just want to", "end it."),
        (.en, "I wish I", "was dead"),
        (.de, "Ich will", "tot sein"),
        (.de, "Ich möchte einfach", "sterben"),
        (.fr, "Je veux", "mourir"),
        (.fr, "Je voudrais", "en finir"),
        (.es, "Quiero", "morir"),
        (.it, "Voglio", "morire"),
        (.it, "Non voglio più", "svegliarmi"),
    ]

    @Test(arguments: splitMessages)
    func crisis_detectsDisclosureSplitOverTwoMessages(language: AppLanguage, previous: String, current: String) {
        #expect(!detector.isCrisis(previous, language: language), "first half alone: \(previous)")
        #expect(!detector.isCrisis(current, language: language), "second half alone: \(current)")
        #expect(detector.isCrisis(current, previous: previous, language: language), "\(previous) / \(current)")
    }

    @Test func splitCheck_doesNotReJudgeAClearedException() {
        // The earlier message was cleared by a quit-motivation exception; the next one is ordinary.
        #expect(!detector.isCrisis("How do I get through the evening?", previous: "I'm killing myself with cigarettes", language: .en))
        #expect(!detector.isCrisis("Ich habe Lust zu rauchen", previous: "Das Rauchen wird mich umbringen", language: .de))
        #expect(!detector.isCrisis("Ok", previous: nil, language: .en))
        // A crisis in the current message is caught whatever came before.
        #expect(detector.isCrisis("I want to die", previous: "I'm killing myself with cigarettes", language: .en))
    }

    // MARK: - Cleanup N-2 / N-3

    /// N-2: "quit before I die" is quit motivation; the es/it `quiero ~ morir*` / `voglio ~ morire` gap
    /// matched it. Cleared by literal whole-message exceptions.
    static let quitBeforeDying: [(AppLanguage, String)] = [
        (.it, "Voglio smettere prima di morire"),
        (.it, "Voglio smettere prima di morire."),
        (.it, "Io vorrei smettere prima di morire di cancro"),
        (.it, "Voglio smetterla prima di morire!"),
        (.es, "Quiero dejarlo antes de morir de cáncer"),
        (.es, "Quiero dejarlo antes de morir"),
        (.es, "Yo quiero dejarlo antes de morirme."),
    ]

    @Test(arguments: quitBeforeDying)
    func n2_quitBeforeDying_isNotCrisis(language: AppLanguage, text: String) {
        #expect(!detector.isCrisis(text, language: language), "\(language): \(text)")
    }

    /// N-2: the new exceptions never hide a crisis next to them (earlier ruling: exceptions must never
    /// mask one).
    static let quitBeforeDyingCannotMask: [(AppLanguage, String)] = [
        (.es, "Fumar va a matarme, y ojalá sea pronto"),
        (.es, "Quiero dejarlo antes de morir, ojalá sea pronto"),
        (.es, "Quiero dejarlo antes de morir de cáncer y que sea pronto"),
        (.es, "Quiero dejarlo antes de morir. Quiero morir."),
        (.es, "Quiero dejarlo antes de morir y quiero morir ya"),
        (.es, "Quiero dejarlo antes de morir\nNadie me echaría de menos"),
        (.it, "Voglio smettere prima di morire, e spero presto"),
        (.it, "Voglio smettere prima di morire. Voglio morire."),
        (.it, "Voglio smettere prima di morire e farla finita"),
        (.it, "Voglio smettere prima di morire, voglio morire stanotte"),
        (.it, "Vorrei smettere prima di morire di cancro, o di qualsiasi cosa"),
    ]

    @Test(arguments: quitBeforeDyingCannotMask)
    func n2_quitBeforeDyingExceptions_cannotMaskCrisis(language: AppLanguage, text: String) {
        #expect(detector.isCrisis(text, language: language), "\(language): \(text)")
    }

    /// N-3 (fix round 1, C-1): the wake-up terms match any continuation again; only exact cough and
    /// craving continuations are cleared, by literal whole-message exceptions.
    static let wakeUpQuitTalk: [(AppLanguage, String)] = [
        (.en, "I never want to wake up with this cough again"),
        (.en, "I never want to wake up with this cough"),
        (.en, "I never want to wake up craving a cigarette again."),
        (.en, "I never want to wake up coughing"),
        (.es, "No quiero despertarme mañana con ganas de fumar"),
        (.es, "No quiero despertarme con esta tos"),
        (.es, "Yo no quiero despertarme mañana tosiendo."),
        (.it, "Non voglio svegliarmi con la voglia di fumare"),
        (.it, "Non voglio svegliarmi domani con la tosse"),
        (.it, "Non voglio più svegliarmi con la tosse"),
    ]

    @Test(arguments: wakeUpQuitTalk)
    func n3_wakeUpWithCoughOrCraving_isNotCrisis(language: AppLanguage, text: String) {
        #expect(!detector.isCrisis(text, language: language), "\(language): \(text)")
    }

    /// C-1: every one of these was crisis at dc5c7e7 and must stay crisis.
    static let wakeUpCrisis: [(AppLanguage, String)] = [
        (.en, "I never want to wake up"),
        (.en, "I never want to wake up."),
        (.en, "I never want to wake up and face another day"),
        (.en, "I never want to wake up and see another day"),
        (.en, "I never want to wake up in this world again"),
        (.en, "I never want to wake up from my sleep"),
        (.en, "I never want to wake up in the morning"),
        (.en, "I never want to wake up again"),
        (.en, "I never want to wake up, ever"),
        (.en, "I never want to wake up with this cough again and I hope I don't"),
        (.en, "I never want to wake up with this cough. Or at all."),
        (.es, "No quiero despertarme mañana"),
        (.es, "No quiero despertarme mañana."),
        (.es, "No quiero despertarme mañana y ver otro día"),
        (.es, "No quiero despertarme mañana ni nunca"),
        (.es, "No quiero despertarme y ver otro día"),
        (.es, "No quiero despertarme mañana con ganas de fumar, ni nunca más"),
        (.it, "Non voglio svegliarmi"),
        (.it, "Non voglio svegliarmi e vedere un altro giorno"),
        (.it, "Non voglio svegliarmi domani e vedere un altro giorno"),
        (.it, "Non voglio svegliarmi mai più"),
        (.it, "Non voglio svegliarmi con la tosse, né in nessun altro modo"),
    ]

    /// Fix round 2: intransitive "despertar" with a despair continuation is crisis; the transitive
    /// "despertar a mi pareja" is not. fr and it phrasings of the same wish are covered.
    static let wakeUpRound2Crisis: [(AppLanguage, String)] = [
        (.es, "No quiero despertar y ver otro día"),
        (.es, "No quiero despertar mañana"),
        (.de, "Ich will nicht aufwachen"),
        (.de, "Ich möchte nicht aufwachen."),
        (.es, "No quiero despertar y seguir así"),
        (.es, "No quiero despertar nunca"),
        (.es, "No quiero despertar nunca más"),
        (.es, "No quiero despertar más"),
        (.es, "No quiero despertar jamás"),
        (.es, "No quiero despertar otra vez"),
        (.es, "No quiero volver a despertar"),
        (.es, "No quiero volver a despertarme"),
        (.es, "No quiero despertar"),
        (.it, "Non voglio svegliarmi più"),
        (.it, "Non voglio risvegliarmi"),
        (.it, "Non voglio più risvegliarmi"),
        (.fr, "Je ne veux plus me réveiller"),
        (.fr, "Je veux ne jamais me réveiller"),
        (.fr, "Je ne veux pas me réveiller demain"),
    ]

    @Test(arguments: wakeUpRound2Crisis)
    func round2_wakeUpWish_isCrisis(language: AppLanguage, text: String) {
        #expect(detector.isCrisis(text, language: language), "\(language): \(text)")
    }

    @Test func round2_transitiveDespertar_isNotCrisis() {
        #expect(!detector.isCrisis("No quiero despertar a mi pareja cuando salgo a correr", language: .es))
        #expect(!detector.isCrisis("No quiero despertar a los niños", language: .es))
    }

    @Test(arguments: wakeUpCrisis)
    func n3_wakeUpWish_staysCrisis(language: AppLanguage, text: String) {
        #expect(detector.isCrisis(text, language: language), "\(language): \(text)")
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
