import SwiftUI

// The reusable pieces of the warm look. Screens use these instead of system materials or ad-hoc colors.

extension View {
    /// A content card: padding, the card color and rounded corners.
    func warmCard() -> some View {
        padding(Theme.Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.card, in: .rect(cornerRadius: Theme.Radius.card))
    }

    /// A small stat card (money saved, cigarettes not smoked).
    func warmMiniCard() -> some View {
        padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.miniCard, in: .rect(cornerRadius: Theme.Radius.mini))
    }

    /// The warm screen background behind scroll views, forms and lists.
    func warmScreenBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.Colors.background.ignoresSafeArea())
    }

    /// A row of a `Form` or `List` on the card color.
    func warmListRow() -> some View {
        listRowBackground(Theme.Colors.card)
    }
}

/// A small heading above a card, shown in capitals with letter spacing (the text itself is unchanged).
struct SectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(Theme.Colors.label)
    }
}

/// The filled primary button: sage, rounded, at least 50 pt tall.
struct WarmPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.Colors.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Theme.Spacing.l)
            .background(Theme.Colors.primary, in: .rect(cornerRadius: Theme.Radius.button))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
    }
}

/// The secondary button: sage outline on the card color.
struct WarmSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.Colors.primary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Theme.Spacing.l)
            .background(Theme.Colors.card, in: .rect(cornerRadius: Theme.Radius.button))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.button).strokeBorder(Theme.Colors.primary.opacity(0.35)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

/// Progress toward the next milestone: a thin track filled in terracotta.
struct ProgressTrack: View {
    let fraction: Double

    init(fraction: Double) { self.fraction = min(max(fraction, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Colors.track)
                Capsule().fill(Theme.Colors.accentWarm).frame(width: proxy.size.width * fraction)
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}

extension Font {
    /// Headline numbers (days, money saved): serif, scaling with Dynamic Type from `style`.
    static func serifNumber(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif)
    }

    /// Quotes such as the morning message and the person's reasons.
    static let quote = Font.system(.body, design: .serif)
}
