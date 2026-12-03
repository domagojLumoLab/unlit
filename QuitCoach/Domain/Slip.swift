import Foundation

enum Trigger: String, Codable, CaseIterable {
    case coffee, stress, alcohol, afterMeal, boredom, social, other
}

struct Slip: Codable, Equatable {
    var id: UUID
    var date: Date
    var cigarettes: Int
    var trigger: Trigger?
}
