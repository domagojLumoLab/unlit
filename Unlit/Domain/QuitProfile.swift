import Foundation

enum QuitPhase: Codable, Equatable {
    case preparing(quitDate: Date)
    case quit
}

enum RelapseMode: String, Codable {
    case restart, continueAndLog
}

struct QuitProfile: Codable, Equatable {
    var phase: QuitPhase
    var streakStart: Date?
    var cigarettesPerDay: Int
    var cigarettesPerPack: Int
    var packPrice: Decimal
    var currencyCode: String
    var reasons: [String]
    var relapseMode: RelapseMode
    var bankedSavings: Decimal
    var savingsAccrualStart: Date?
    /// When the person usually wants a cigarette, picked in onboarding (optional). Morning tips use them.
    var triggers: [Trigger]

    init(
        phase: QuitPhase,
        streakStart: Date? = nil,
        cigarettesPerDay: Int,
        cigarettesPerPack: Int,
        packPrice: Decimal,
        currencyCode: String,
        reasons: [String] = [],
        relapseMode: RelapseMode = .restart,
        bankedSavings: Decimal = 0,
        savingsAccrualStart: Date? = nil,
        triggers: [Trigger] = []
    ) {
        self.phase = phase
        self.streakStart = streakStart
        self.cigarettesPerDay = cigarettesPerDay
        self.cigarettesPerPack = cigarettesPerPack
        self.packPrice = packPrice
        self.currencyCode = currencyCode
        self.reasons = reasons
        self.relapseMode = relapseMode
        self.bankedSavings = bankedSavings
        self.savingsAccrualStart = savingsAccrualStart
        self.triggers = triggers
    }
}

extension QuitProfile {
    private enum CodingKeys: String, CodingKey {
        case phase, streakStart, cigarettesPerDay, cigarettesPerPack, packPrice, currencyCode, reasons
        case relapseMode, bankedSavings, savingsAccrualStart, triggers
    }

    /// Profiles saved before `triggers` existed have no such key: they decode with none.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            phase: try c.decode(QuitPhase.self, forKey: .phase),
            streakStart: try c.decodeIfPresent(Date.self, forKey: .streakStart),
            cigarettesPerDay: try c.decode(Int.self, forKey: .cigarettesPerDay),
            cigarettesPerPack: try c.decode(Int.self, forKey: .cigarettesPerPack),
            packPrice: try c.decode(Decimal.self, forKey: .packPrice),
            currencyCode: try c.decode(String.self, forKey: .currencyCode),
            reasons: try c.decode([String].self, forKey: .reasons),
            relapseMode: try c.decode(RelapseMode.self, forKey: .relapseMode),
            bankedSavings: try c.decode(Decimal.self, forKey: .bankedSavings),
            savingsAccrualStart: try c.decodeIfPresent(Date.self, forKey: .savingsAccrualStart),
            triggers: try c.decodeIfPresent([Trigger].self, forKey: .triggers) ?? []
        )
    }
}
