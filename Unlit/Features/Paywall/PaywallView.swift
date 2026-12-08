import SwiftUI

/// Unlit Pro: the onboarding step after the triggers, and the whole screen while the app is locked.
struct PaywallView: View {
    let viewModel: PaywallViewModel
    @State private var showingHelp = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        OnboardingPage(
            title: String(localized: "Keep going with Unlit"),
            subtitle: String(localized: "Everything you need for the weeks ahead, in one place.")
        ) {
            VStack(alignment: .leading, spacing: 20) {
                features
                offersSection
                statusNotes
                legalLinks
            }
        } footer: {
            footer
        }
        .task { if viewModel.state == .loading { await viewModel.load() } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingHelp = true } label: {
                    Text("Need help now?")
                }
            }
        }
        .sheet(isPresented: $showingHelp) { UrgentHelpSheet(viewModel: viewModel) }
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(viewModel.features) { feature in
                Label {
                    Text(feature.text)
                } icon: {
                    Image(systemName: feature.symbol).foregroundStyle(OnboardingStyle.accent)
                }
            }
        }
    }

    @ViewBuilder private var offersSection: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .unavailable:
            VStack(alignment: .leading, spacing: 8) {
                Text("The App Store can't be reached right now.")
                Button("Try again") { Task { await viewModel.load() } }
            }
        case .ready, .purchasing, .pending:
            VStack(spacing: 10) {
                ForEach(viewModel.offers) { offer in
                    offerRow(offer)
                }
            }
        }
    }

    private func offerRow(_ offer: SubscriptionOffer) -> some View {
        let selected = viewModel.selectedID == offer.id
        return Button {
            viewModel.selectedID = offer.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.period == .year ? String(localized: "Yearly") : String(localized: "Monthly"))
                        .font(.headline)
                    Text(offer.period == .year
                         ? String(localized: "\(offer.displayPrice) per year")
                         : String(localized: "\(offer.displayPrice) per month"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if offer.period == .year {
                    Text("Best value")
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(OnboardingStyle.accent.opacity(0.15), in: .capsule)
                }
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? OnboardingStyle.accent : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .background(.quaternary.opacity(selected ? 0.8 : 0.4), in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? OnboardingStyle.accent : .clear, lineWidth: 2))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var statusNotes: some View {
        if viewModel.state == .pending {
            HintText(String(localized: "Your purchase is waiting for approval. Unlit opens as soon as it's approved."))
        }
        if viewModel.purchaseFailed {
            HintText(String(localized: "The purchase didn't go through. Please try again."))
        }
        if viewModel.restoreFoundNothing {
            HintText(String(localized: "No active subscription was found for this Apple ID."))
        }
    }

    private var legalLinks: some View {
        VStack(alignment: .leading, spacing: 10) {
            HintText(String(localized: "Payment is charged to your Apple ID. The subscription renews automatically unless you cancel it at least 24 hours before the end of the current period. You can cancel anytime in your Apple ID settings."))
            HStack(spacing: 16) {
                Button("Restore purchases") { Task { await viewModel.restore() } }
                Button("Terms of Use") { openURL(AppLinks.terms) }
                Button("Privacy Policy") { openURL(AppLinks.privacyPolicy) }
            }
            .font(.footnote)
        }
    }

    @ViewBuilder private var footer: some View {
        if viewModel.isUnlocked {
            PrimaryButton(title: String(localized: "Continue")) { viewModel.continueUnlocked() }
        } else if let offer = viewModel.selectedOffer {
            if offer.hasFreeTrial {
                Text(offer.period == .year
                     ? String(localized: "1 week free, then \(offer.displayPrice) per year")
                     : String(localized: "1 week free, then \(offer.displayPrice) per month"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            PrimaryButton(
                title: offer.hasFreeTrial ? String(localized: "Start your free week") : String(localized: "Subscribe"),
                enabled: viewModel.state == .ready || viewModel.state == .pending
            ) {
                Task { await viewModel.purchase() }
            }
        }
    }
}
