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
        savingsAccrualStart: Date? = nil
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
    }
}
