import SwiftUI

/// "Your milestones" as medals: earned ones in metal with their date, the next one with the time left
/// and a progress ring, later ones as outlines.
struct MilestonesView: View {
    let rows: [MilestoneRow]
    var streak: WeekStreak?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: Theme.Spacing.l)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                summary
                LazyVGrid(columns: columns, spacing: Theme.Spacing.xl) {
                    ForEach(rows) { row in
                        cell(row)
                    }
                }
            }
            .padding(Theme.Spacing.screen)
        }
        .warmScreenBackground()
        .navigationTitle(Text("Your milestones"))
    }

    private var earnedCount: Int { rows.filter { if case .reached = $0.state { true } else { false } }.count }

    private var summary: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("\(earnedCount) of \(rows.count) medals")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.Colors.textPrimary)
            if let streak {
                Text("\(streak.weeks) weeks smoke-free in a row")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func cell(_ row: MilestoneRow) -> some View {
        VStack(spacing: Theme.Spacing.s) {
            ZStack {
                if case .next = row.state {
                    Circle()
                        .stroke(Theme.Colors.primary.opacity(0.35), lineWidth: 2)
                        .frame(width: 84, height: 84)
                }
                MedalView(milestone: row.milestone, earned: isReached(row))
            }
            .frame(height: 86)
            Text(row.milestone.name)
                .font(.subheadline.weight(isNext(row) ? .semibold : .regular))
                .foregroundStyle(isLater(row) ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                .multilineTextAlignment(.center)
            detail(row.state)
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityValue(value(row.state))
    }

    @ViewBuilder
    private func detail(_ state: MilestoneRow.State) -> some View {
        switch state {
        case .reached(let date):
            Text(date, format: .dateTime.day().month())
        case .next(let date):
            Text(date, format: .relative(presentation: .named))
        case .later:
            Text(verbatim: " ").accessibilityHidden(true)
        }
    }

    private func value(_ state: MilestoneRow.State) -> Text {
        switch state {
        case .reached: Text("Reached")
        case .next: Text("Next")
        case .later: Text("Not yet")
        }
    }

    private func isReached(_ row: MilestoneRow) -> Bool { if case .reached = row.state { true } else { false } }
    private func isNext(_ row: MilestoneRow) -> Bool { if case .next = row.state { true } else { false } }
    private func isLater(_ row: MilestoneRow) -> Bool { row.state == .later }
}
