import SwiftUI

/// The full-screen moment for a reached milestone: the title, what the body is doing by now, what was
/// saved, and one button. Shown over every tab; it stays until "Continue", which marks it celebrated.
struct MilestoneCelebrationView: View {
    let celebration: MilestoneCelebration
    let currencyCode: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var appeared = false

    var body: some View {
        ZStack {
            Theme.Colors.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: Theme.Spacing.xl) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 56, weight: .regular))
                        .foregroundStyle(Theme.Colors.accentWarm)
                        .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                        .accessibilityHidden(true)
                    Text(celebration.milestone.celebrationTitle)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleFocused)
                    if celebration.isRepeat {
                        Text("Starting again is part of quitting, and this one counts.")
                            .font(.body)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    if let fact = celebration.fact {
                        Text(fact)
                            .font(.quote)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .warmCard()
                    }
                    HStack(alignment: .top, spacing: Theme.Spacing.m) {
                        stat(celebration.moneySaved.formatted(.currency(code: currencyCode)), label: String(localized: "saved"))
                        let notSmoked = CountSentence.split(
                            String(localized: "\(celebration.cigarettesNotSmoked) cigarettes not smoked", comment: "Shown as a number with the rest of the text under it. Keep %lld in every plural variant."))
                        stat(notSmoked.number, label: notSmoked.caption)
                    }
                }
                .padding(Theme.Spacing.screen)
                .padding(.top, Theme.Spacing.xxl)
                .opacity(appeared || reduceMotion ? 1 : 0)
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: onContinue) {
                    Text("Continue").frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(WarmPrimaryButtonStyle())
                .padding(Theme.Spacing.screen)
            }
        }
        .accessibilityAddTraits(.isModal)
        .onAppear {
            if !reduceMotion { withAnimation(.spring(duration: 0.6, bounce: 0.3)) { appeared = true } }
            titleFocused = true
        }
    }

    private func stat(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(value)
                .font(.serifNumber(.title))
                .foregroundStyle(Theme.Colors.primary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.l)
        .background(Theme.Colors.miniCard, in: RoundedRectangle(cornerRadius: Theme.Radius.mini))
        .accessibilityElement(children: .combine)
    }
}
