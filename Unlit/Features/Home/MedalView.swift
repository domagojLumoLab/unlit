import SwiftUI

/// A milestone's medal: metal by tier with its symbol when earned, a quiet outline while still ahead.
struct MedalView: View {
    let milestone: Milestone
    var earned: Bool
    var size: CGFloat = 72
    /// Moves a highlight across the metal (the celebration); off under Reduce Motion.
    var shines = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if earned {
                Circle().fill(AngularGradient(colors: metal + [metal[0]], center: .center))
                Circle()
                    .fill(LinearGradient(colors: [metal[1], metal[2]], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay { Circle().strokeBorder(.white.opacity(0.45), lineWidth: max(1, size * 0.02)) }
                    .padding(size * 0.09)
                Image(systemName: milestone.symbol)
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: size * 0.02, y: size * 0.015)
                if shines && !reduceMotion { shine }
            } else {
                Circle().fill(Theme.Colors.track.opacity(0.5))
                Circle()
                    .strokeBorder(Theme.Colors.label.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                Image(systemName: milestone.symbol)
                    .font(.system(size: size * 0.32, weight: .regular))
                    .foregroundStyle(Theme.Colors.label.opacity(0.6))
            }
        }
        .frame(width: size, height: size)
        .shadow(color: earned ? metal[2].opacity(0.35) : .clear, radius: size * 0.08, y: size * 0.05)
        .accessibilityHidden(true)
    }

    private var metal: [Color] {
        switch milestone.tier {
        case .bronze: [Color(red: 0.80, green: 0.52, blue: 0.32), Color(red: 0.93, green: 0.70, blue: 0.50), Color(red: 0.62, green: 0.37, blue: 0.20)]
        case .silver: [Color(red: 0.62, green: 0.66, blue: 0.70), Color(red: 0.86, green: 0.89, blue: 0.92), Color(red: 0.45, green: 0.50, blue: 0.55)]
        case .gold: [Color(red: 0.88, green: 0.68, blue: 0.22), Color(red: 0.99, green: 0.86, blue: 0.48), Color(red: 0.70, green: 0.50, blue: 0.10)]
        }
    }

    /// A soft band of light that sweeps over the medal every few seconds.
    private var shine: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3
            LinearGradient(
                colors: [.clear, .white.opacity(0.55), .clear],
                startPoint: .leading, endPoint: .trailing)
                .frame(width: size * 0.35)
                .rotationEffect(.degrees(20))
                .offset(x: (t * 2.2 - 1.1) * size)
        }
        .clipShape(Circle())
        .blendMode(.plusLighter)
    }
}
