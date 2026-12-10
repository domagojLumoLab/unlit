import SwiftUI

/// The first onboarding step, and Unlit's main promise: everything happens on this iPhone.
struct WelcomeView: View {
    let viewModel: OnboardingViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownPoints = 0

    private struct Point: Identifiable {
        let id: Int
        let symbol: String
        let title: String
        let detail: String
    }

    private let points = [
        Point(id: 1, symbol: "iphone",
              title: String(localized: "Your coach lives on your iPhone"),
              detail: String(localized: "It answers right on your phone, not in the cloud. What you tell it never leaves your iPhone.")),
        Point(id: 2, symbol: "lock.shield",
              title: String(localized: "Your data stays yours"),
              detail: String(localized: "Your progress, reasons and check-ins are saved only on this iPhone.")),
        Point(id: 3, symbol: "person.crop.circle.badge.xmark",
              title: String(localized: "No account, no tracking"),
              detail: String(localized: "No sign-up, no ads, and nothing is sent to us.")),
    ]

    var body: some View {
        OnboardingPage(
            title: String(localized: "Quit smoking. Privately."),
            subtitle: String(localized: "Unlit helps you through cravings and keeps everything on your iPhone.")
        ) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                badge
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    ForEach(points) { point in
                        if shownPoints >= point.id {
                            row(point).transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                }
                // Room for all three from the start, so the page does not grow while they appear.
                .frame(minHeight: 300, alignment: .top)
            }
            .padding(.top, Theme.Spacing.s)
        } footer: {
            PrimaryButton(title: String(localized: "Get started")) { viewModel.next(from: .welcome) }
        }
        .task { await reveal() }
    }

    /// The app mark with a lock: the promise in one picture.
    private var badge: some View {
        ZStack(alignment: .bottomTrailing) {
            Image("LaunchMark")
                .resizable()
                .scaledToFit()
                .padding(14)
                .frame(width: 84, height: 84)
                .background(Color("LaunchBackground"), in: .rect(cornerRadius: 20))
            Image(systemName: "lock.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.Colors.onPrimary)
                .frame(width: 32, height: 32)
                .background(Theme.Colors.accentWarm, in: .circle)
                .overlay(Circle().strokeBorder(Theme.Colors.background, lineWidth: 3))
                .offset(x: 8, y: 8)
        }
        .accessibilityHidden(true)
    }

    private func row(_ point: Point) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.l) {
            Image(systemName: point.symbol)
                .font(.title3)
                .foregroundStyle(Theme.Colors.primary)
                .frame(width: 44, height: 44)
                .background(Theme.Colors.miniCard, in: .rect(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(point.title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Text(point.detail).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func reveal() async {
        guard shownPoints == 0 else { return }
        if reduceMotion { shownPoints = points.count; return }
        for count in 1...points.count {
            try? await Task.sleep(for: .milliseconds(count == 1 ? 300 : 350))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.5)) { shownPoints = count }
        }
    }
}
