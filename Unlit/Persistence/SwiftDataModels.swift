import Foundation
import SwiftData

// These @Model classes never leave Persistence/; stores map them to domain structs.

/// Single-row profile. The QuitProfile is stored as an encoded Codable blob because
/// it contains an enum with associated values and Decimals.
@Model
final class ProfileRecord {
    var data: Data
    init(data: Data) { self.data = data }
}

@Model
final class SlipRecord {
    var id: UUID
    var date: Date
    var cigarettes: Int
    var triggerRaw: String?
    init(_ slip: Slip) {
        id = slip.id; date = slip.date; cigarettes = slip.cigarettes
        triggerRaw = slip.trigger?.rawValue
    }
    var domain: Slip {
        Slip(id: id, date: date, cigarettes: cigarettes, trigger: triggerRaw.flatMap(Trigger.init(rawValue:)))
    }
}

@Model
final class CheckInRecord {
    var id: UUID
    var date: Date
    var text: String
    var reply: String?
    /// Mood raw values joined by commas; empty for entries saved before moods existed.
    var moodsRaw: String = ""
    init(_ c: CheckIn) {
        id = c.id; date = c.date; text = c.text; reply = c.reply
        moodsRaw = c.moods.map(\.rawValue).joined(separator: ",")
    }
    var domain: CheckIn {
        let moods = moodsRaw.split(separator: ",").compactMap { Mood(rawValue: String($0)) }
        return CheckIn(id: id, date: date, text: text, reply: reply, moods: moods)
    }
}

@Model
final class SmokeLogRecord {
    var id: UUID
    var date: Date
    var triggerRaw: String
    init(_ e: SmokeLogEntry) { id = e.id; date = e.date; triggerRaw = e.trigger.rawValue }
    var domain: SmokeLogEntry {
        SmokeLogEntry(id: id, date: date, trigger: Trigger(rawValue: triggerRaw) ?? .other)
    }
}

@Model
final class MorningMessageRecord {
    var date: Date
    var text: String
    var isAIGenerated: Bool
    init(_ m: MorningMessage) { date = m.date; text = m.text; isAIGenerated = m.isAIGenerated }
    var domain: MorningMessage { MorningMessage(date: date, text: text, isAIGenerated: isAIGenerated) }
}
