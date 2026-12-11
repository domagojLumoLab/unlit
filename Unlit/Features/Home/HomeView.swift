import SwiftUI

/// Home: the day count in a ring, today's card, medals and body, and SOS pinned at the bottom. Shows `PreparationView` before the quit date.
struct HomeView: View {
    let viewModel: HomeViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var bigNumberSize = 64
    @ScaledMetric(relativeTo: .largeTitle) private var ringSize = 196

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
                if viewModel.isPreparing {
                    PreparationView(viewModel: viewModel)
                } else {
                    hero
                    statsRow
                }
                dayCard
                if !viewModel.isPreparing {
                    tilesRow
                }
                if viewModel.saveFailed {
                    Text("Something could not be saved. Please try again.")
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                if !viewModel.isPreparing {
                    // Quiet and away from SOS, so it never reads as the second main choice.
                    Button(action: viewModel.openSlip) {
                        Text("I smoked")
                            .font(.subheadline)
                            .underline()
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .padding(.horizontal, Theme.Spacing.screen)
            .padding(.vertical, Theme.Spacing.s)
        }
        .warmScreenBackground()
        // Always within reach of the thumb, above the tab bar, whatever is scrolled.
        .safeAreaInset(edge: .bottom) { sosButton }
        // No navigation bar here, so scrolled content would run under the clock: cover that strip.
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: 0)
                .background(Theme.Colors.background.ignoresSafeArea(edges: .top))
        }
        .navigationTitle(Text("Home"))
        .toolbar(.hidden, for: .navigationBar)
        // A check-in saved on the other tab closes the evening card when Home is back on screen.
        .task { await viewModel.refreshCheckIns() }
    }

    private var sosButton: some View {
        Button(action: viewModel.openSOS) {
            Label {
                Text("SOS")
            } icon: {
                Image(systemName: "wind")
            }
            .font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 58)
        }
        .buttonStyle(WarmPrimaryButtonStyle())
        .shadow(color: Theme.Colors.primary.opacity(0.25), radius: 12, y: 6)
        .accessibilityHint(Text("Opens help for a craving"))
        .padding(.horizontal, Theme.Spacing.screen)
        .padding(.top, Theme.Spacing.m)
        .padding(.bottom, Theme.Spacing.s)
        .background {
            LinearGradient(colors: [Theme.Colors.background.opacity(0), Theme.Colors.background],
                           startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        }
    }

    /// The day count inside a ring that fills toward the next medal.
    private var hero: some View {
        let snapshot = viewModel.snapshot
        let days = CountSentence.split(
            String(localized: "\(snapshot.daysSmokeFree) days smoke-free", comment: "Shown as a large number with the rest of the text under it. Keep %lld in every plural variant."))
        return VStack(spacing: Theme.Spacing.m) {
            ZStack {
                Circle().stroke(Theme.Colors.track, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: viewModel.medalProgress ?? 1)
                    .stroke(Theme.Colors.accentWarm, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.6), value: viewModel.medalProgress)
                VStack(spacing: 0) {
                    Text(verbatim: days.number)
                        .font(.system(size: bigNumberSize, design: .serif))
                        .foregroundStyle(Theme.Colors.primary)
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Text(verbatim: days.caption)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(duration(hours: snapshot.hoursSmokeFree))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .padding(Theme.Spacing.xl)
            }
            .frame(width: min(ringSize, 300), height: min(ringSize, 300))
            if let next = viewModel.nextMilestone, case .next(let date) = next.state {
                Text("Next: \(next.milestone.name), \(date.formatted(.relative(presentation: .named)))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.s)
        .accessibilityElement(children: .combine)
    }

    private var statsRow: some View {
        let snapshot = viewModel.snapshot
        let money = snapshot.moneySaved.formatted(.currency(code: viewModel.profile.currencyCode))
        let notSmoked = CountSentence.split(
            String(localized: "\(snapshot.cigarettesNotSmoked) cigarettes not smoked", comment: "Shown as a number with the rest of the text under it. Keep %lld in every plural variant."))
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.s))
        return layout {
            stat(value: money, label: String(localized: "saved"))
            stat(value: notSmoked.number, label: notSmoked.caption)
            if let streak = viewModel.weekStreak {
                let weeks = CountSentence.split(String(localized: "\(streak.weeks) weeks in a row"))
                stat(value: weeks.number, label: weeks.caption)
            }
        }
        // All tiles as tall as the tallest, with each one's text centred in it.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Medals and the body's recovery, side by side; each opens its own screen.
    private var tilesRow: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.s))
        return layout {
            Button(action: viewModel.openMilestones) {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    if let medal = latestMedal {
                        MedalView(milestone: medal, earned: true, size: 40)
                    } else {
                        MedalView(milestone: .day1, earned: false, size: 40)
                    }
                    SectionLabel(String(localized: "Medals"))
                    Text("\(earnedCount) of \(Milestone.allCases.count) medals")
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .warmCard()
            }
            .buttonStyle(.plain)
            if viewModel.nextFact != nil {
                Button(action: viewModel.openRecoveryTimeline) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Image(systemName: "lungs.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.Colors.primary)
                            .frame(height: 40)
                            .accessibilityHidden(true)
                        SectionLabel(String(localized: "Your body"))
                        if let progress = viewModel.milestoneProgress {
                            ProgressTrack(fraction: progress)
                                .padding(.top, Theme.Spacing.xs)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .warmCard()
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var earnedCount: Int {
        viewModel.milestoneRows.filter { if case .reached = $0.state { true } else { false } }.count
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

    /// The newest medal earned, shown on the card.
    private var latestMedal: Milestone? {
        viewModel.milestoneRows.last { if case .reached = $0.state { true } else { false } }?.milestone
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(value)
                .font(.serifNumber(.title3))
                .foregroundStyle(Theme.Colors.primary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .lineLimit(2)
        }
        .frame(maxHeight: .infinity, alignment: .leading)
        .warmMiniCard()
        .accessibilityElement(children: .combine)
    }

    private func duration(hours: Double) -> String {
        let total = Int(hours)
        return String(localized: "\(total / 24) d \(total % 24) h")
    }
}
