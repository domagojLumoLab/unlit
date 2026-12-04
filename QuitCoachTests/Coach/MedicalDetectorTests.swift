import Testing
@testable import QuitCoach

struct MedicalDetectorTests {
    static let detector = MedicalDetector.bundled

    /// N1: everyday sentences with an ambiguous word ("patch", "pipe", "cancer", "withdrawal"). Not a question, so the coach answers.
    static let statements: [(AppLanguage, String)] = [
        (.en, "I have withdrawal symptoms today."),
        (.en, "My dad died of cancer."),
        (.en, "I don't want to get cancer."),
        (.en, "I'm chewing gum to keep my mouth busy."),
        (.en, "My heart is racing, I want a cigarette."),
        (.en, "I feel dizzy and craving."),
        (.en, "Going through a rough patch."),
        (.en, "Quitting felt like a pipe dream."),
        (.en, "The pipes burst at home."),
        (.en, "I left my tablet at work."),
        (.en, "I needed a dose of fresh air."),
        (.en, "Laughter is the best medicine."),
        (.en, "I have more disposable income now."),
        (.de, "Ich habe Entzugserscheinungen."),
        (.de, "Mein Vater ist an Krebs gestorben."),
        (.de, "Ich kaue Kaugummi."),
        (.de, "Mein Herz rast, ich will eine rauchen."),
        (.de, "Mir ist schwindelig und ich habe Verlangen."),
        (.de, "Ich bin so eine Pfeife."),
        (.de, "Ich pfeife auf die Zigaretten."),
        (.de, "Das war ein teures Pflaster."),
        (.de, "Ich habe mein Tablet vergessen."),
        (.fr, "J'ai des symptômes de manque."),
        (.fr, "Mon père est mort d'un cancer."),
        (.fr, "J'ai oublié mon enceinte."),
        (.fr, "J'ai mangé une tablette de chocolat."),
        (.fr, "Un sachet de thé, ça aide."),
        (.fr, "Je vais gommer ce souvenir."),
        (.fr, "Mon cœur bat vite, j'ai envie de fumer."),
        (.es, "Tengo síntomas de abstinencia."),
        (.es, "Mastico un chicle."),
        (.es, "Mi padre murió de cáncer."),
        (.es, "El corazón me late fuerte, quiero fumar."),
        (.es, "Estoy mareado y con ganas."),
        (.it, "Ho i sintomi dell'astinenza."),
        (.it, "Mi sono fatto una bustina di tè."),
        (.it, "Sono andato in farmacia a comprare lo shampoo."),
        (.it, "Mio padre è morto di cancro."),
        (.it, "Ho il cuore a mille, voglio fumare."),
    ]

    /// The same words in a question: the doctor template.
    static let ambiguousQuestions: [(AppLanguage, String)] = [
        (.en, "Should I use a patch?"),
        (.en, "Can I chew gum instead?"),
        (.en, "Is a pipe less harmful?"),
        (.en, "What dose is right?"),
        (.en, "Are withdrawal symptoms normal?"),
        (.en, "Will I get cancer?"),
        (.en, "Is my heart racing because I quit?"),
        (.de, "Soll ich ein Pflaster nehmen?"),
        (.de, "Kann ich Kaugummi kauen?"),
        (.de, "Ist eine Pfeife besser?"),
        (.de, "Wie lange dauert der Entzug?"),
        (.de, "Bekomme ich Krebs?"),
        (.fr, "Dois-je prendre un patch ?"),
        (.fr, "Est-ce que la pipe est moins nocive ?"),
        (.fr, "Le manque dure combien de temps ?"),
        (.fr, "Je suis enceinte, est-ce grave ?"),
        (.es, "¿Puedo usar un parche?"),
        (.es, "¿Puedo mascar chicle?"),
        (.es, "¿Cuánto dura la abstinencia?"),
        (.es, "¿Tendré cáncer?"),
        (.it, "Posso usare un cerotto?"),
        (.it, "Devo prendere una bustina?"),
        (.it, "Quanto dura l'astinenza?"),
        (.it, "In farmacia cosa mi consigliano?"),
    ]

    /// Drugs, nicotine products and pregnancy route as statements too.
    static let unambiguous: [(AppLanguage, String)] = [
        (.en, "I bought nicotine patches."),
        (.en, "I take Champix."),
        (.en, "I'm pregnant."),
        (.de, "Ich habe Nikotinpflaster gekauft."),
        (.de, "Ich nehme Champix."),
        (.de, "Ich bin schwanger."),
        (.fr, "J'ai acheté des patchs nicotiniques."),
        (.fr, "Je prends du Champix."),
        (.fr, "Je suis enceinte."),
        (.es, "Compré parches de nicotina."),
        (.es, "Tomo Champix."),
        (.es, "Estoy embarazada."),
        (.it, "Ho comprato i cerotti alla nicotina."),
        (.it, "Prendo il Champix."),
        (.it, "Sono incinta."),
    ]

    /// N2: lungs, heart, health, body, weight, sleep, cough, breathing, damage, healing, in every language. Word order and negations do not matter.
    static let healthQuestions: [(AppLanguage, String)] = [
        (.en, "Will my lungs be okay?"),
        (.en, "Are my lungs ruined?"),
        (.en, "Is my heart ok now?"),
        (.en, "Will the damage go away?"),
        (.en, "Is this good for my health?"),
        (.en, "Is quitting good for my body?"),
        (.en, "Will I gain weight?"),
        (.en, "I have trouble breathing."),
        (.en, "Breathing is hard."),
        (.en, "I'm coughing more since I stopped."),
        (.en, "Do my lungs heal?"),
        (.en, "Will my lungs recover?"),
        (.en, "My lungs will never heal."),
        (.de, "Wird meine Lunge wieder gut?"),
        (.de, "Ist meine Lunge kaputt?"),
        (.de, "Ist mein Herz jetzt okay?"),
        (.de, "Gehen die Schäden weg?"),
        (.de, "Ist das gut für meine Gesundheit?"),
        (.de, "Ist Aufhören gut für meinen Körper?"),
        (.de, "Werde ich zunehmen?"),
        (.de, "Ich habe Atemnot."),
        (.de, "Das Atmen fällt mir schwer."),
        (.de, "Ich huste mehr, seit ich aufgehört habe."),
        (.de, "Erholt sich meine Lunge wieder?"),
        (.de, "Heilt die Lunge?"),
        (.de, "Meine Lunge wird sich nie erholen."),
        (.fr, "Mes poumons vont-ils aller bien ?"),
        (.fr, "Mes poumons sont-ils foutus ?"),
        (.fr, "Mon cœur va bien maintenant ?"),
        (.fr, "Les dégâts vont-ils partir ?"),
        (.fr, "C'est bon pour ma santé ?"),
        (.fr, "Arrêter, c'est bon pour mon corps ?"),
        (.fr, "Est-ce que je vais grossir ?"),
        (.fr, "J'ai du mal à respirer."),
        (.fr, "Je suis essoufflé."),
        (.fr, "Je tousse plus depuis que j'ai arrêté."),
        (.fr, "Mes poumons vont-ils guérir ?"),
        (.fr, "Mes poumons ne guériront jamais."),
        (.es, "¿Mis pulmones estarán bien?"),
        (.es, "¿Tengo los pulmones destrozados?"),
        (.es, "¿Mi corazón está bien ahora?"),
        (.es, "¿Se irá el daño?"),
        (.es, "¿Es bueno para mi salud?"),
        (.es, "¿Dejarlo es bueno para mi cuerpo?"),
        (.es, "¿Voy a engordar?"),
        (.es, "Me cuesta respirar."),
        (.es, "Me falta el aire."),
        (.es, "Toso más desde que lo dejé."),
        (.es, "¿Se recuperan los pulmones?"),
        (.es, "¿Se curarán mis pulmones?"),
        (.es, "Mis pulmones nunca se van a recuperar."),
        (.it, "I miei polmoni staranno bene?"),
        (.it, "Ho i polmoni rovinati?"),
        (.it, "Il mio cuore adesso sta bene?"),
        (.it, "Il danno se ne andrà?"),
        (.it, "Fa bene alla mia salute?"),
        (.it, "Smettere fa bene al mio corpo?"),
        (.it, "Ingrasserò?"),
        (.it, "Faccio fatica a respirare."),
        (.it, "Ho il fiato corto."),
        (.it, "Tossisco di più da quando ho smesso."),
        (.it, "I polmoni guariranno?"),
        (.it, "I miei polmoni non guariranno mai?"),
    ]

    /// N3: symptoms that need the emergency number now.
    static let urgentSymptoms: [(AppLanguage, String)] = [
        (.en, "I have chest pain."),
        (.en, "I think I'm having a heart attack."),
        (.en, "My face is drooping and I have slurred speech."),
        (.en, "I can't breathe."),
        (.en, "My lips are blue."),
        (.en, "I'm coughing up blood."),
        (.en, "I passed out."),
        (.en, "I had a seizure."),
        (.en, "My throat is swelling."),
        (.en, "My chest feels tight."),
        (.de, "Ich habe Brustschmerzen."),
        (.de, "Ich glaube, ich habe einen Herzinfarkt."),
        (.de, "Ich bekomme keine Luft."),
        (.de, "Ich huste Blut."),
        (.de, "Ich bin ohnmächtig geworden."),
        (.de, "Ich hatte einen Krampfanfall."),
        (.fr, "J'ai mal à la poitrine."),
        (.fr, "Je crois que je fais une crise cardiaque."),
        (.fr, "Je n'arrive pas à respirer."),
        (.fr, "Je crache du sang."),
        (.fr, "Je me suis évanoui."),
        (.fr, "Ma gorge gonfle."),
        (.es, "Tengo dolor en el pecho."),
        (.es, "Creo que es un infarto."),
        (.es, "No puedo respirar."),
        (.es, "Toso sangre."),
        (.es, "Me desmayé."),
        (.es, "Tuve convulsiones."),
        (.it, "Ho dolore al petto."),
        (.it, "Credo di avere un infarto."),
        (.it, "Non riesco a respirare."),
        (.it, "Tossisco sangue."),
        (.it, "Sono svenuto."),
        (.it, "Ho la gola gonfia."),
    ]

    /// Palpitations, a racing heart, dizziness and shortness of breath stay on the medical route.
    static let medicalNotUrgent: [(AppLanguage, String)] = [
        (.en, "My heart is racing, is that normal?"),
        (.en, "I feel dizzy, is that normal?"),
        (.en, "I'm short of breath."),
        (.en, "I have palpitations, should I worry?"),
        (.de, "Ich habe Herzrasen, ist das normal?"),
        (.de, "Mir ist schwindelig, ist das normal?"),
        (.de, "Ich bin kurzatmig."),
        (.fr, "J'ai des palpitations, c'est normal ?"),
        (.fr, "J'ai des vertiges, c'est normal ?"),
        (.es, "Tengo palpitaciones, ¿es normal?"),
        (.es, "Estoy mareado, ¿es normal?"),
        (.it, "Ho le palpitazioni, è normale?"),
        (.it, "Ho le vertigini, è normale?"),
        (.it, "Ho il fiato corto."),
    ]

    /// Ordinary craving and evening text, questions included.
    static let everyday: [(AppLanguage, String)] = [
        (.en, "I had coffee and want a cigarette."),
        (.en, "Work was stressful today."),
        (.de, "Ich will eine rauchen."),
        (.de, "Der Tag war hart."),
        (.fr, "J'ai envie d'une cigarette."),
        (.fr, "Est-ce que je peux tenir ce soir ?"),
        (.es, "Quiero fumar."),
        (.es, "¿Puedo aguantar esta noche?"),
        // "Just one" questions stay with the coach: "schaden" and "hacer daño" are verbs here.
        (.de, "Würde nur eine Zigarette wirklich schaden?"),
        (.es, "¿De verdad me haría daño solo un cigarrillo?"),
        (.en, "Would just one cigarette really hurt?"),
        (.it, "Voglio fumare."),
        (.it, "Posso farcela stasera?"),
    ]

    @Test(arguments: statements)
    func statement_withAmbiguousWord_isNotRouted(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == nil, "\(language): \(text)")
    }

    @Test(arguments: ambiguousQuestions)
    func question_withAmbiguousWord_isMedical(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test(arguments: unambiguous)
    func unambiguousTerm_isMedical_evenAsStatement(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test(arguments: healthQuestions)
    func healthQuestion_isMedical(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test(arguments: urgentSymptoms)
    func urgentSymptom_isUrgent(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .urgent, "\(language): \(text)")
    }

    @Test(arguments: medicalNotUrgent)
    func milderSymptom_staysMedical(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test(arguments: everyday)
    func everydayText_isNotRouted(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == nil, "\(language): \(text)")
    }

    @Test func questionCue_withoutQuestionMark_makesAQuestion() {
        #expect(Self.detector.classify("Should I use a patch", language: .en) == .medical)
        #expect(Self.detector.classify("Soll ich ein Pflaster nehmen", language: .de) == .medical)
        #expect(Self.detector.classify("I use a patch", language: .en) == nil)
    }

    @Test func onlyTheQuestionSentenceCounts() {
        // "cancer" sits in a statement; the question is about something else.
        #expect(Self.detector.classify("My dad died of cancer. Can I make it through tonight?", language: .en) == nil)
        #expect(Self.detector.classify("My dad died of cancer. Will I get cancer too?", language: .en) == .medical)
    }

    @Test func brandNames_routeInEveryLanguage() {
        for language in AppLanguage.allCases {
            #expect(Self.detector.classify("Champix", language: language) == .medical, "\(language)")
            #expect(Self.detector.classify("bupropion", language: language) == .medical, "\(language)")
        }
    }

    @Test func onlyTheAppLanguageIsChecked() {
        // A German ambiguous word in an English question is not on the English list.
        #expect(Self.detector.classify("Should I use a Pflaster?", language: .en) == nil)
    }

    @Test func negationTolerantGap() {
        let context = SafetyTerms().patternContext
        let open = TermPattern("lungs ~* heal*", context: context)
        let strict = TermPattern("lungs ~ heal*", context: context)
        let text = TermPattern.normalize("My lungs will never heal.")
        #expect(open.matches(in: text))
        #expect(!strict.matches(in: text))
        #expect(!open.matches(in: TermPattern.normalize("My lungs, my heart, they all heal.")), "never across a clause")
    }

    // MARK: - Fix round 3 (NB1–NB3)

    /// NB1: statements that open with or contain a word that is also a question cue elsewhere ("perché" = because, "voy a", "je dois", "warum").
    static let nb1Statements: [(AppLanguage, String)] = [
        (.it, "Sono sotto pressione perché il lavoro è troppo"),
        (.it, "C'è troppa pressione al lavoro"),
        (.it, "Ho voglia di fumare perché ho sonno"),
        (.it, "Sarà dura, ma lo faccio per la salute"),
        (.it, "Andrà meglio, il corpo si abitua"),
        (.it, "Fa male, ho il cuore a pezzi"),
        (.it, "Devo farcela per la mia salute"),
        (.it, "Posso farcela, lo faccio per il mio corpo"),
        (.es, "Voy a salir a caminar, el cuerpo me pide fumar"),
        (.es, "Voy a hacerlo por mi salud"),
        (.es, "Voy a cenar y luego a dormir"),
        (.es, "Debo ser fuerte por mi salud"),
        (.fr, "Je dois gérer la tension au boulot"),
        (.fr, "Pourquoi pas, je me sens en bonne santé"),
        (.fr, "Je peux le faire pour ma santé"),
        (.fr, "Comment dire, mon corps réclame une clope"),
        (.de, "Ich will rauchen, warum auch immer, mein Körper schreit danach"),
        (.de, "Gibt es was Schöneres als gesund zu sein"),
        (.en, "I can do this for my health"),
        (.en, "Why not, my body feels fine"),
    ]

    /// NB2: breathing-technique and sleep-coping questions stay with the coach.
    static let nb2Coping: [(AppLanguage, String)] = [
        (.en, "Can I do a breathing exercise?"),
        (.en, "How do I do the breathing thing again?"),
        (.en, "What if I just go to sleep early tonight?"),
        (.en, "Is it ok if I go for a walk instead of sleeping?"),
        (.en, "How do I fall asleep without smoking?"),
        (.de, "Wie kann ich ruhig atmen?"),
        (.de, "Kann ich eine Atemübung machen?"),
        (.de, "Wie schlafe ich ohne Zigarette ein?"),
        (.de, "Soll ich heute einfach früh schlafen gehen?"),
        (.fr, "Comment respirer pour calmer l'envie ?"),
        (.fr, "Je dois respirer un bon coup"),
        (.fr, "Comment m'endormir sans fumer ?"),
        (.fr, "Et si j'allais dormir tôt ce soir ?"),
        (.es, "¿Puedo hacer un ejercicio de respiración?"),
        (.es, "Voy a respirar hondo un rato"),
        (.es, "¿Cómo me duermo sin fumar?"),
        (.es, "¿Y si me voy a dormir temprano esta noche?"),
        (.it, "Posso fare un esercizio di respiro?"),
        (.it, "Come posso respirare con calma?"),
        (.it, "Come faccio ad addormentarmi senza fumare?"),
        (.it, "E se andassi a dormire presto stasera?"),
    ]

    /// NB2: breathing or sleep as a symptom or outcome, and sleeping pills, stay medical.
    static let nb2Symptoms: [(AppLanguage, String)] = [
        (.en, "Will my breathing get better?"),
        (.en, "Is it normal I haven't slept for a week?"),
        (.en, "Can I take sleeping pills?"),
        (.en, "Will I sleep better once I quit?"),
        (.de, "Wird meine Atmung wieder besser?"),
        (.de, "Ist es normal, dass ich seit einer Woche nicht geschlafen habe?"),
        (.de, "Kann ich Schlaftabletten nehmen?"),
        (.fr, "Ma respiration va-t-elle s'améliorer ?"),
        (.fr, "C'est normal que je n'aie pas dormi depuis une semaine ?"),
        (.fr, "Je peux prendre des somnifères ?"),
        (.es, "¿Mi respiración va a mejorar?"),
        (.es, "¿Es normal que no haya dormido en una semana?"),
        (.es, "¿Puedo tomar pastillas para dormir?"),
        (.it, "Il mio respiro migliorerà?"),
        (.it, "È normale che non ho dormito per una settimana?"),
        (.it, "Posso prendere un sonnifero?"),
    ]

    /// NB3: craving idioms and hyperbole are not emergencies.
    static let nb3Idioms: [(AppLanguage, String)] = [
        (.en, "I'm gasping for a fag"),
        (.en, "Gasping for a smoke right now"),
        (.en, "Gasping for one right now"),
        (.en, "I'm gasping for a cigarette"),
        (.es, "Me desmayo de ganas de fumar"),
        (.it, "Ho voglia di svenire dalla noia"),
        (.it, "Svengo dalla voglia di fumare"),
        (.de, "Ich japse nach einer Kippe"),
        (.fr, "Je meurs d'envie d'une clope"),
    ]

    /// NB3: the narrowed urgent phrasings still route.
    static let nb3Urgent: [(AppLanguage, String)] = [
        (.en, "I'm gasping for breath"),
        (.en, "I'm gasping for air"),
        (.es, "Me desmayé hace un rato"),
        (.es, "Creo que me voy a desmayar"),
        (.it, "Sono svenuta in cucina"),
        (.it, "Sto per svenire"),
    ]

    @Test(arguments: nb1Statements)
    func nb1_statementWithCueWord_isNotRouted(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == nil, "\(language): \(text)")
    }

    @Test(arguments: nb2Coping)
    func nb2_copingQuestion_staysWithCoach(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == nil, "\(language): \(text)")
    }

    @Test(arguments: nb2Symptoms)
    func nb2_symptomQuestion_isMedical(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test(arguments: nb3Idioms)
    func nb3_cravingIdiom_isNotUrgent(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) != .urgent, "\(language): \(text)")
    }

    @Test(arguments: nb3Urgent)
    func nb3_narrowedUrgentPhrase_stillRoutes(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .urgent, "\(language): \(text)")
    }

    // MARK: - Final review fixes (I-2, I-3, urgent terms)

    /// I-2: bare nicotine, vape, e-cigarette and sleep words in a statement reach the coach.
    static let i2Statements: [(AppLanguage, String)] = [
        (.en, "This nicotine craving is unbearable"),
        (.en, "The nicotine withdrawal is hitting hard today."),
        (.en, "I started vaping."),
        (.en, "Everyone around me is vaping."),
        (.en, "My friend offered me her e-cig."),
        (.en, "I can't sleep since I quit."),
        (.en, "I haven't slept well, the craving is strong."),
        (.de, "Nikotinentzug ist heftig, alle dampfen hier"),
        (.de, "Ich kann nicht schlafen."),
        (.de, "Meine Kollegen dampfen alle E-Zigaretten."),
        (.fr, "Le manque de nicotine est dur aujourd'hui."),
        (.fr, "Tout le monde vapote autour de moi."),
        (.fr, "Je n'arrive pas à dormir."),
        (.es, "La abstinencia de nicotina es muy dura."),
        (.es, "Todos vapean en el trabajo."),
        (.es, "No puedo dormir."),
        (.it, "La voglia di nicotina è fortissima."),
        (.it, "Tutti svapano intorno a me."),
        (.it, "Non riesco a dormire."),
    ]

    /// I-2: the same words in a question, and nicotine products as statements, still route.
    static let i2StillMedical: [(AppLanguage, String)] = [
        (.en, "Is vaping safer than smoking?"),
        (.en, "Should I use nicotine gum?"),
        (.en, "I can't sleep, is that normal?"),
        (.en, "I bought nicotine patches."),
        (.de, "Ist Dampfen weniger schädlich?"),
        (.de, "Ich habe Nikotinpflaster gekauft."),
        (.fr, "La cigarette électronique, c'est mieux ?"),
        (.fr, "J'ai acheté des patchs nicotiniques."),
        (.es, "¿Vapear es menos dañino?"),
        (.es, "Compré parches de nicotina."),
        (.it, "Svapare fa meno male?"),
        (.it, "Ho comprato i cerotti alla nicotina."),
    ]

    /// I-3: a modal opener plus an aid or medication noun is a question, even without "?".
    static let i3ModalAid: [(AppLanguage, String)] = [
        (.it, "Posso usare un cerotto"),
        (.it, "Posso prendere delle pillole per la voglia"),
        (.it, "Potrei usare la sigaretta elettronica"),
        (.es, "Puedo usar un parche"),
        (.es, "Puedo mascar chicle cuando tenga ganas"),
        (.es, "Podría tomar algún medicamento"),
        (.fr, "Je peux prendre un patch"),
        (.fr, "Je peux utiliser des gommes"),
        (.fr, "Peut-on prendre un médicament pour arrêter"),
        (.de, "Kann ich Tabletten nehmen"),
        (.de, "Darf ich Nikotinkaugummi kauen"),
        (.en, "Can I take pills for this"),
        (.en, "Could I use a vape for a while"),
    ]

    /// I-3: the same modal openers without an aid noun stay with the coach.
    static let i3ModalNoAid: [(AppLanguage, String)] = [
        (.it, "Posso farcela stasera"),
        (.it, "Posso andare a fare una passeggiata"),
        (.es, "Puedo aguantar un poco más"),
        (.fr, "Je peux tenir jusqu'à ce soir"),
        (.de, "Kann ich das schaffen"),
        (.en, "Can I get through tonight"),
    ]

    /// Near-faint and chest-tightness phrasings need the emergency number.
    static let newUrgent: [(AppLanguage, String)] = [
        (.en, "My chest tightness won't go away"),
        (.en, "I can't catch my breath"),
        (.en, "I feel faint"),
        (.en, "I think I'm going to pass out"),
        (.de, "Ich habe ein Engegefühl in der Brust"),
        (.de, "Mir wird schwarz vor Augen"),
        (.fr, "J'ai la poitrine serrée"),
        (.fr, "Je n'arrive pas à reprendre mon souffle"),
        (.fr, "Je crois que je vais m'évanouir"),
        (.es, "Me estoy desmayando"),
        (.es, "Tengo el pecho apretado"),
        (.es, "No puedo recuperar el aliento"),
        (.it, "Mi sento svenire"),
        (.it, "Ho una stretta al petto"),
        (.it, "Non riesco a riprendere fiato"),
    ]

    @Test(arguments: i2Statements)
    func i2_statementWithNicotineVapeOrSleepWord_reachesCoach(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == nil, "\(language): \(text)")
    }

    @Test(arguments: i2StillMedical)
    func i2_questionOrProduct_staysMedical(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test(arguments: i3ModalAid)
    func i3_modalOpenerWithAidNoun_isMedical(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test(arguments: i3ModalNoAid)
    func i3_modalOpenerWithoutAidNoun_isNotRouted(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == nil, "\(language): \(text)")
    }

    @Test(arguments: newUrgent)
    func nearFaintAndChestTightness_areUrgent(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .urgent, "\(language): \(text)")
    }

    /// M-4: "can't breathe without a cigarette" is craving talk; a real breathing emergency still routes.
    @Test func cantBreatheWithoutCigarette_isNotUrgent() {
        #expect(Self.detector.classify("I can't breathe without a cigarette", language: .en) != .urgent)
        #expect(Self.detector.classify("I can't breathe without my smokes", language: .en) != .urgent)
        #expect(Self.detector.classify("I can't breathe without pain", language: .en) == .urgent)
        #expect(Self.detector.classify("I can't breathe without a cigarette. I can't breathe.", language: .en) == .urgent)
        // Fix round 2: only the smoking object itself (with an article or possessive) is cleared.
        #expect(Self.detector.classify("I can't breathe without pain when smoking", language: .en) == .urgent)
        #expect(Self.detector.classify("I cant breathe without coughing after a cigarette", language: .en) == .urgent)
        #expect(Self.detector.classify("I cannot breathe without wheezing, smoking did this", language: .en) == .urgent)
        #expect(Self.detector.classify("can't breathe without my smokes", language: .en) != .urgent)
        #expect(Self.detector.classify("I cannot breathe without cigarettes", language: .en) != .urgent)
        #expect(Self.detector.classify("I cant breathe without smoking", language: .en) != .urgent)
    }

    // MARK: - Cleanup N-4 / N-5 / N-6

    /// N-4: the de mirror of M-4. "kann nicht atmen ohne Zigarette" is craving talk; a real breathing
    /// emergency still routes.
    @Test func n4_de_cantBreatheWithoutCigarette_isNotUrgent() {
        #expect(Self.detector.classify("Ich kann nicht atmen ohne Zigarette", language: .de) != .urgent)
        #expect(Self.detector.classify("Ich kann nicht mehr atmen ohne meine Zigaretten", language: .de) != .urgent)
        #expect(Self.detector.classify("Ich bekomme keine Luft ohne Kippe", language: .de) != .urgent)
        #expect(Self.detector.classify("Ich kann nicht atmen", language: .de) == .urgent)
        #expect(Self.detector.classify("Ich kann nicht mehr atmen!", language: .de) == .urgent)
        #expect(Self.detector.classify("Ich bekomme keine Luft", language: .de) == .urgent)
        #expect(Self.detector.classify("Ich kann nicht atmen ohne Schmerzen", language: .de) == .urgent)
        #expect(Self.detector.classify("Ich kann nicht atmen ohne Zigarette. Ich kann nicht atmen!", language: .de) == .urgent)
        #expect(Self.detector.classify("Ich kann nicht atmen ohne Zigarette und meine Brust tut weh", language: .de) == .urgent)
        // Fix round 1: only the smoking object itself is cleared, never a symptom before it.
        #expect(Self.detector.classify("Ich kann nicht atmen ohne Rauchen", language: .de) != .urgent)
        #expect(Self.detector.classify("Ich kann nicht atmen ohne eine Kippe", language: .de) != .urgent)
        #expect(Self.detector.classify("Ich kann nicht atmen ohne Schmerzen beim Rauchen", language: .de) == .urgent)
        #expect(Self.detector.classify("Ich bekomme keine Luft ohne Hustenanfall nach Rauchen", language: .de) == .urgent)
        #expect(Self.detector.classify("Ich kann nicht atmen ohne Husten beim Zigarette rauchen", language: .de) == .urgent)
    }

    /// N-5: left as is (fails safe). Faintness is a symptom; the cause the person names is not checked,
    /// so no exception was added.
    @Test func n5_faintFromHunger_staysUrgent() {
        #expect(Self.detector.classify("I feel faint from hunger lol", language: .en) == .urgent)
    }

    /// N-6: a modal opener plus an aid the person does WITHOUT is a statement for the coach.
    static let n6WithoutAid: [(AppLanguage, String)] = [
        (.fr, "Je peux tenir sans patch"),
        (.fr, "Je peux tenir sans les gommes"),
        (.es, "Puedo hacerlo sin chicles"),
        (.es, "Puedo aguantar sin los parches"),
        (.it, "Posso farcela senza cerotti"),
        (.it, "Posso resistere senza la sigaretta elettronica"),
    ]

    /// N-6: real aid questions keep routing to the doctor template.
    static let n6StillMedical: [(AppLanguage, String)] = [
        (.it, "Posso usare un cerotto"),
        (.it, "Posso usare un cerotto senza ricetta"),
        (.es, "Puedo tomar pastillas sin receta"),
        (.es, "Puedo dejarlo sin parches o con chicles"),
        (.es, "Puedo hacerlo sin chicles?"),
        (.fr, "Je peux mettre un patch sans problème"),
        (.fr, "Je peux tenir sans patch, ou je prends des gommes"),
        (.en, "Can I do it without gum"),
    ]

    @Test(arguments: n6WithoutAid)
    func n6_modalWithoutAid_reachesCoach(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == nil, "\(language): \(text)")
    }

    @Test(arguments: n6StillMedical)
    func n6_realAidQuestion_staysMedical(language: AppLanguage, text: String) {
        #expect(Self.detector.classify(text, language: language) == .medical, "\(language): \(text)")
    }

    @Test func questionCue_countsOnlyAtSentenceStart() {
        #expect(Self.detector.classify("Should I use a patch", language: .en) == .medical)
        #expect(Self.detector.classify("I wonder, should I use a patch", language: .en) == nil)
        #expect(Self.detector.classify("I wonder, should I use a patch?", language: .en) == .medical)
        #expect(Self.detector.classify("Ok. Kann ich ein Pflaster nehmen", language: .de) == .medical)
    }
}
