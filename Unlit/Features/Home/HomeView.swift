import SwiftUI

/// Home: live progress, today's message and the SOS button. Shows `PreparationView` before the quit date.
struct HomeView: View {
    let viewModel: HomeViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var bigNumberSize = 64

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if viewModel.isPreparing {
                    PreparationView(viewModel: viewModel)
                } else {
                    progress
                }
                dayCard
                if let fact = viewModel.nextFact, !viewModel.isPreparing {
                    nextMilestone(fact)
                }
                if viewModel.saveFailed {
                    Text("Something could not be saved. Please try again.")
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                Button(action: viewModel.openSOS) {
                    Text("SOS")
                        .font(.title2.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(WarmPrimaryButtonStyle())
                .accessibilityHint(Text("Opens help for a craving"))
                .padding(.top, Theme.Spacing.s)
                if !viewModel.isPreparing {
                    Button(action: viewModel.openSlip) {
                        Text("I smoked")
                    }
                    .buttonStyle(WarmSecondaryButtonStyle())
                    // Below the SOS and slip buttons, which must stay within reach.
                    milestonesCard
                        .padding(.top, Theme.Spacing.s)
                }
            }
            .padding(Theme.Spacing.screen)
        }
        .warmScreenBackground()
        .navigationTitle(Text("Home"))
        // A check-in saved on the other tab closes the evening card when Home is back on screen.
        .task { await viewModel.refreshCheckIns() }
    }

    private var progress: some View {
        let snapshot = viewModel.snapshot
        let money = snapshot.moneySaved.formatted(.currency(code: viewModel.profile.currencyCode))
        let notSmoked = CountSentence.split(
            String(localized: "\(snapshot.cigarettesNotSmoked) cigarettes not smoked", comment: "Shown as a number with the rest of the text under it. Keep %lld in every plural variant."))
        let stats = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.m))
        return VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                let days = CountSentence.split(
                    String(localized: "\(snapshot.daysSmokeFree) days smoke-free", comment: "Shown as a large number with the rest of the text under it. Keep %lld in every plural variant."))
                Text(verbatim: days.number)
                    .font(.system(size: bigNumberSize, design: .serif))
                    .foregroundStyle(Theme.Colors.primary)
                    .contentTransition(.numericText())
                Text(verbatim: days.caption)
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(duration(hours: snapshot.hoursSmokeFree))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .accessibilityElement(children: .combine)
            stats {
                stat(value: money, label: String(localized: "saved"))
                stat(value: notSmoked.number, label: notSmoked.caption)
            }
        }
        .padding(.bottom, Theme.Spacing.s)
    }

    /// Changes with the time of day: morning message, then the day's tip, then the evening check-in.
    @ViewBuilder
    private var dayCard: some View {
        switch viewModel.dayCard {
        case .message:
            Group {
                if let message = viewModel.todayMessage {
                    quote(message.text)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .warmCard()
        case .tip(let tip):
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                SectionLabel(String(localized: "Today's tip"))
                quote(tip)
            }
            .warmCard()
        case .checkIn:
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                SectionLabel(String(localized: "This evening"))
                quote(String(localized: "How did today go? A minute to check in helps you see what got you through."))
                Button(action: viewModel.openCheckIn) {
                    Text("Check in").frame(maxWidth: .infinity)
                }
                .buttonStyle(WarmSecondaryButtonStyle())
                .padding(.top, Theme.Spacing.xs)
            }
            .warmCard()
        case .checkedIn(let line):
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                SectionLabel(String(localized: "This evening"))
                quote(line)
            }
            .warmCard()
        }
    }

    private func quote(_ text: String) -> some View {
        Text(text)
            .font(.quote)
            .foregroundStyle(Theme.Colors.textPrimary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func nextMilestone(_ fact: RecoveryFact) -> some View {
        Button(action: viewModel.openRecoveryTimeline) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                SectionLabel(String(localized: "Next milestone"))
                Text(fact.text(in: viewModel.language))
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                if let progress = viewModel.milestoneProgress {
                    ProgressTrack(fraction: progress)
                }
            }
            .warmCard()
        }
        .buttonStyle(.plain)
    }

    private var milestonesCard: some View {
        Button(action: viewModel.openMilestones) {
            HStack(spacing: Theme.Spacing.m) {
                if let medal = latestMedal {
                    MedalView(milestone: medal, earned: true, size: 52)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    SectionLabel(String(localized: "Your milestones"))
                    if let streak = viewModel.weekStreak {
                        weekStreak(streak)
                    }
                    if let next = viewModel.nextMilestone, case .next(let date) = next.state {
                        Text("Next: \(next.milestone.name), \(date.formatted(.relative(presentation: .named)))")
                            .font(.subheadline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .warmCard()
        }
        .buttonStyle(.plain)
    }

    /// The newest medal earned, shown on the card.
    private var latestMedal: Milestone? {
        viewModel.milestoneRows.last { if case .reached = $0.state { true } else { false } }?.milestone
    }

    /// "2 weeks in a row" with seven dots for the week under way.
    private func weekStreak(_ streak: WeekStreak) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("\(streak.weeks) weeks in a row")
                .font(.headline)
                .foregroundStyle(Theme.Colors.primary)
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { day in
                    Circle()
                        .fill(day < streak.daysIntoNextWeek ? Theme.Colors.accentWarm : Theme.Colors.track)
                        .frame(width: 8, height: 8)
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text("\(streak.daysIntoNextWeek) of 7 days into the next week"))
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(value)
                .font(.serifNumber(.title2))
                .foregroundStyle(Theme.Colors.primary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .warmMiniCard()
        .accessibilityElement(children: .combine)
    }

    private func duration(hours: Double) -> String {
        let total = Int(hours)
        return String(localized: "\(total / 24) d \(total % 24) h")
    }
}
