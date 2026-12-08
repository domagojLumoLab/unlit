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

    /// A text field on the card color with a visible border.
    func warmField() -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, 10)
            .background(Theme.Colors.card, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.Colors.label.opacity(0.5)))
    }

    /// A choice row (phase, triggers, subscription offers): a card, with a sage border when selected.
    func warmChoiceRow(selected: Bool) -> some View {
        padding(Theme.Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.card, in: .rect(cornerRadius: Theme.Radius.mini))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.mini)
                    .strokeBorder(selected ? Theme.Colors.primary : Theme.Colors.track, lineWidth: selected ? 2 : 1)
            )
            .contentShape(.rect)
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

/// The filled primary button: sage, rounded, at least 50 pt tall. The emergency call button passes
/// `urgent` / `onUrgent` instead.
struct WarmPrimaryButtonStyle: ButtonStyle {
    var fill = Theme.Colors.primary
    var text = Theme.Colors.onPrimary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Theme.Spacing.l)
            .background(fill, in: .rect(cornerRadius: Theme.Radius.button))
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
