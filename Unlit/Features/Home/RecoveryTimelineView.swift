import SwiftUI

/// The recovery milestones, reached ones first.
struct RecoveryTimelineView: View {
    let facts: [RecoveryFact]
    let hoursSmokeFree: Double
    let language: AppLanguage

    var body: some View {
        List(facts, id: \.id) { fact in
            let reached = fact.afterHours <= hoursSmokeFree
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: reached ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(reached ? Theme.Colors.accentWarm : Theme.Colors.label)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(fact.text(in: language)).foregroundStyle(Theme.Colors.textPrimary)
                    Text(fact.source).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(reached ? Text("Reached") : Text("Not yet"))
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Recovery"))
    }
}
