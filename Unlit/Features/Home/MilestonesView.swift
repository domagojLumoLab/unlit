import SwiftUI

/// "Your milestones": reached ones with their date, the next one with the time left, later ones dimmed.
struct MilestonesView: View {
    let rows: [MilestoneRow]

    var body: some View {
        List(rows) { row in
            HStack(spacing: Theme.Spacing.m) {
                icon(row.state)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text(row.milestone.name)
                        .font(.body.weight(isNext(row) ? .semibold : .regular))
                        .foregroundStyle(isLater(row) ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    detail(row.state)
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
            .accessibilityValue(value(row.state))
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Your milestones"))
    }

    @ViewBuilder
    private func icon(_ state: MilestoneRow.State) -> some View {
        switch state {
        case .reached:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Colors.accentWarm)
        case .next:
            Image(systemName: "circle.dotted").foregroundStyle(Theme.Colors.primary)
        case .later:
            Image(systemName: "circle").foregroundStyle(Theme.Colors.label)
        }
    }

    @ViewBuilder
    private func detail(_ state: MilestoneRow.State) -> some View {
        switch state {
        case .reached(let date):
            Text(date, format: .dateTime.day().month())
        case .next(let date):
            Text(date, format: .relative(presentation: .named))
        case .later:
            EmptyView()
        }
    }

    private func value(_ state: MilestoneRow.State) -> Text {
        switch state {
        case .reached: Text("Reached")
        case .next: Text("Next")
        case .later: Text("Not yet")
        }
    }

    private func isNext(_ row: MilestoneRow) -> Bool { if case .next = row.state { true } else { false } }
    private func isLater(_ row: MilestoneRow) -> Bool { row.state == .later }
}
