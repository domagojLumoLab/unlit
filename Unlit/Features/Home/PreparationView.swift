import SwiftUI

/// Before the quit date: countdown, "I smoked just now" with a trigger, and the top triggers so far.
struct PreparationView: View {
    let viewModel: HomeViewModel
    @State private var trigger: Trigger = .other
    @ScaledMetric(relativeTo: .largeTitle) private var bigNumberSize = 64

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                let days = CountSentence.split(
                    String(localized: "\(viewModel.daysUntilQuit ?? 0) days until your quit date", comment: "Shown as a large number with the rest of the text under it. Keep %lld in every plural variant."))
                Text(verbatim: days.number)
                    .font(.system(size: bigNumberSize, design: .serif))
                    .foregroundStyle(Theme.Colors.primary)
                    .contentTransition(.numericText())
                Text(verbatim: days.caption)
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
            .accessibilityElement(children: .combine)
            .padding(.bottom, Theme.Spacing.s)
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                Text("Noticing helps. What was it about?")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Picker("Trigger", selection: $trigger) {
                    ForEach(Trigger.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                Button {
                    Task { await viewModel.logSmoke(trigger: trigger) }
                } label: {
                    Text("I smoked just now")
                }
                .buttonStyle(WarmSecondaryButtonStyle())
            }
            .warmCard()

            if !viewModel.topTriggers.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    SectionLabel(String(localized: "Your most common triggers"))
                    ForEach(viewModel.topTriggers, id: \.trigger) { item in
                        HStack {
                            Text(item.trigger.title).foregroundStyle(Theme.Colors.textPrimary)
                            Spacer()
                            Text(item.count, format: .number)
                                .font(.serifNumber(.body))
                                .foregroundStyle(Theme.Colors.accentWarm)
                        }
                    }
                }
                .warmCard()
            }
        }
    }
}
