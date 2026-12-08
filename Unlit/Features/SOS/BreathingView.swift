import SwiftUI

/// The box-breathing circle. With Reduce Motion on, the circle keeps one size and only the
/// label and the seconds change.
struct BreathingView: View {
    let viewModel: BreathingViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// At accessibility text sizes the label no longer fits inside the circle, so it moves below it.
    private var labelInsideCircle: Bool { !typeSize.isAccessibilitySize }

    private var scale: CGFloat {
        // At rest the circle is large enough to hold its label.
        guard let phase = viewModel.phase else { return 0.8 }
        return phase.isExpanded ? 1 : 0.55
    }

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Theme.Colors.primary.opacity(0.18))
                    .overlay(Circle().strokeBorder(Theme.Colors.primary.opacity(0.5), lineWidth: 2))
                    .scaleEffect(reduceMotion ? 0.8 : scale)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: Double(BreathingViewModel.phaseSeconds)),
                        value: viewModel.phase
                    )
                    .accessibilityHidden(true)
                if labelInsideCircle { labelStack }
            }
            .frame(width: 220, height: 220)
            if !labelInsideCircle { labelStack }

            Button(action: viewModel.start) {
                Text(buttonTitle)
            }
            .buttonStyle(WarmSecondaryButtonStyle())
            // Wraps instead of running off screen at large text sizes.
            .frame(maxWidth: 320)
            .disabled(viewModel.isRunning)
        }
        .frame(maxWidth: .infinity)
    }

    private var labelStack: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.title2.weight(.medium))
                .multilineTextAlignment(.center)
                .frame(maxWidth: labelInsideCircle ? 160 : .infinity)
                .foregroundStyle(Theme.Colors.textPrimary)
            if viewModel.isRunning {
                Text(viewModel.secondsLeft, format: .number)
                    .font(.serifNumber(.title).monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var label: String {
        if let phase = viewModel.phase { return phase.title }
        return viewModel.isFinished ? String(localized: "Well done") : String(localized: "Ready when you are")
    }

    private var buttonTitle: String {
        if viewModel.isRunning { String(localized: "Breathing…") }
        else if viewModel.isFinished { String(localized: "Breathe again") }
        else { String(localized: "Start breathing") }
    }
}
