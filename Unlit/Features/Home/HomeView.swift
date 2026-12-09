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
                Group {
                    if let message = viewModel.todayMessage {
                        Text(message.text)
                            .font(.quote)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .warmCard()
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
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    SectionLabel(String(localized: "Your milestones"))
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
