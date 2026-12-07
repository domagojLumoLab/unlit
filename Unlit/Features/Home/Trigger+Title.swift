import Foundation

extension Trigger {
    var title: String {
        switch self {
        case .coffee: String(localized: "Coffee")
        case .stress: String(localized: "Stress")
        case .alcohol: String(localized: "Alcohol")
        case .afterMeal: String(localized: "After a meal")
        case .boredom: String(localized: "Boredom")
        case .social: String(localized: "Social situation")
        case .wakingUp: String(localized: "After waking up")
        case .driving: String(localized: "Driving")
        case .workBreak: String(localized: "Breaks at work")
        case .other: String(localized: "Something else")
        }
    }
}
