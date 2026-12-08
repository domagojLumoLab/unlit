import SwiftUI

/// The crisis card shown by SOS and the evening check-in: the country line, a call button only when
/// the line has a number, and the findahelpline.com link for every other country.
struct CrisisCardView: View {
    let line: CrisisLine
    /// `tel:` link; nil when the line has no number.
    let callURL: URL?
    let helplineURL: URL
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You are not alone")
                .font(.headline)
                .foregroundStyle(Theme.Colors.textPrimary)
            Text(line.name).foregroundStyle(Theme.Colors.textSecondary)
            if let callURL {
                Button { openURL(callURL) } label: {
                    Label(line.phone, systemImage: "phone.fill")
                }
                .buttonStyle(WarmPrimaryButtonStyle())
            } else {
                Text(line.phone).foregroundStyle(Theme.Colors.textPrimary)
            }
            Link(destination: helplineURL) {
                Text("Find a helpline in your country")
            }
            .foregroundStyle(Theme.Colors.primary)
        }
        .warmCard()
        .accessibilityElement(children: .contain)
    }
}

/// The emergency card for urgent symptoms (chest pain, stroke signs, …): the regional emergency
/// number (112, 911, 999) with a call button. Not a crisis line.
struct EmergencyCardView: View {
    let line: EmergencyLine
    /// `tel:` link; nil when the number is not dialable.
    let callURL: URL?
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Call for help now", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(Theme.Colors.urgent)
            Text(line.name).foregroundStyle(Theme.Colors.textPrimary)
            if let callURL {
                Button { openURL(callURL) } label: {
                    Label(line.phone, systemImage: "phone.fill")
                }
                .buttonStyle(WarmPrimaryButtonStyle(fill: Theme.Colors.urgent, text: Theme.Colors.onUrgent))
            } else {
                Text(line.phone).font(.headline).foregroundStyle(Theme.Colors.urgent)
            }
        }
        .warmCard()
        // The one alarming element on screen: an urgent edge around the card.
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .strokeBorder(Theme.Colors.urgent, lineWidth: 2)
        )
        .accessibilityElement(children: .contain)
    }
}
