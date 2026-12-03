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
                    .foregroundStyle(reached ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(fact.text(in: language))
                    Text(fact.source).font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(reached ? Text("Reached") : Text("Not yet"))
        }
        .navigationTitle(Text("Recovery"))
    }
}
