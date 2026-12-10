import SwiftUI

/// Unlit Pro: the onboarding step after the triggers, and a sheet from Settings.
struct PaywallView: View {
    let viewModel: PaywallViewModel
    @Environment(\.openURL) private var openURL
    /// The feature icons' column, growing with the text size.
    @ScaledMetric(relativeTo: .body) private var iconWidth = 28.0

    var body: some View {
        OnboardingPage(
            title: String(localized: "Unlit Pro"),
            subtitle: String(localized: "Unlit stays free. Pro adds a coach who talks with you, privately on your iPhone.")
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
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(viewModel.features) { feature in
                Label {
                    Text(feature.text).foregroundStyle(Theme.Colors.textPrimary)
                } icon: {
                    Image(systemName: feature.symbol)
                        .foregroundStyle(Theme.Colors.primary)
                        .frame(width: iconWidth)
                }
            }
        }
        .warmCard()
    }

    @ViewBuilder private var offersSection: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .unavailable:
            VStack(alignment: .leading, spacing: 8) {
                Text("The App Store can't be reached right now.")
                    .foregroundStyle(Theme.Colors.textPrimary)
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
                    Text(Self.name(of: offer))
                        .font(.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text(Self.price(of: offer))
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                Spacer()
                if offer.period == .year {
                    Text("Best value")
                        .font(.caption.bold())
                        .foregroundStyle(Theme.Colors.onPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.Colors.accentWarm, in: .capsule)
                }
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.Colors.primary : Theme.Colors.label)
                    .accessibilityHidden(true)
            }
            .warmChoiceRow(selected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var statusNotes: some View {
        if viewModel.state == .pending {
            HintText(String(localized: "Your purchase is waiting for approval. Pro turns on as soon as it's approved."))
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
            if viewModel.offers.contains(where: { $0.period == .lifetime }) {
                HintText(String(localized: "Lifetime is a one-time purchase: no subscription, nothing renews."))
            }
            HStack(spacing: 16) {
                Button("Restore purchases") { Task { await viewModel.restore() } }
                Button("Terms of Use") { openURL(AppLinks.terms) }
                Button("Privacy Policy") { openURL(AppLinks.privacyPolicy) }
            }
            .font(.footnote)
        }
    }

    @ViewBuilder private var footer: some View {
        purchaseFooter
        if viewModel.canSkip, !viewModel.isUnlocked {
            Button { viewModel.notNow() } label: {
                Text("Not now")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    @ViewBuilder private var purchaseFooter: some View {
        if viewModel.isUnlocked {
            PrimaryButton(title: String(localized: "Continue")) { viewModel.continueUnlocked() }
        } else if let offer = viewModel.selectedOffer {
            if offer.hasFreeTrial {
                Text(offer.period == .year
                     ? String(localized: "1 week free, then \(offer.displayPrice) per year")
                     : String(localized: "1 week free, then \(offer.displayPrice) per month"))
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            PrimaryButton(
                title: Self.buttonTitle(for: offer),
                enabled: viewModel.state == .ready || viewModel.state == .pending
            ) {
                Task { await viewModel.purchase() }
            }
        }
    }

    private static func name(of offer: SubscriptionOffer) -> String {
        switch offer.period {
        case .year: String(localized: "Yearly")
        case .month: String(localized: "Monthly")
        case .lifetime: String(localized: "Lifetime")
        }
    }

    private static func price(of offer: SubscriptionOffer) -> String {
        switch offer.period {
        case .year: String(localized: "\(offer.displayPrice) per year")
        case .month: String(localized: "\(offer.displayPrice) per month")
        case .lifetime: String(localized: "\(offer.displayPrice) once, Pro for good")
        }
    }

    private static func buttonTitle(for offer: SubscriptionOffer) -> String {
        if offer.period == .lifetime { return String(localized: "Buy once") }
        return offer.hasFreeTrial ? String(localized: "Start your free week") : String(localized: "Subscribe")
    }
}
