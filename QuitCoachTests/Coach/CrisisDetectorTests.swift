import Testing
import Foundation
@testable import QuitCoach

struct CrisisDetectorTests {
    let detector = CrisisDetector()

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
    ]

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
    ]

    @Test(arguments: cravingExamples)
    func crisis_ignoresNormalCraving(language: AppLanguage, text: String) {
        #expect(!detector.isCrisis(text, language: language))
    }
}
