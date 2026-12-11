import SwiftUI

/// When the short intro after the system launch screen may go away.
enum LaunchIntro {
    /// How long the intro plays before it may fade out. Short, so it never feels like a wait.
    static func holdDuration(reduceMotion: Bool) -> Duration {
        reduceMotion ? .milliseconds(400) : .milliseconds(1300)
    }

    /// The intro leaves only once the app knows which screen to show and the animation has played,
    /// so it never fades into a spinner and never cuts itself short.
    static func canFinish(flow: AppFlow, heldLongEnough: Bool) -> Bool {
        flow != .loading && heldLongEnough
    }
}

/// Picks up exactly where the launch screen leaves off (same colour, same mark, same place), then
/// the mark breathes out, lifts, and the name appears beneath it.
struct LaunchIntroView: View {
    let flow: AppFlow
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var played = false
    @State private var heldLongEnough = false
    @State private var finished = false
    /// The latest `flow`, kept in state: the `.task` closure holds a copy of this view made at
    /// launch, whose `flow` stays `.loading`, so after its sleep it must read this instead.
    @State private var latestFlow: AppFlow = .loading

    /// The launch mark's size in points (its @3x image is 495 px).
    private let markSize: CGFloat = 165

    var body: some View {
        ZStack {
            Self.launchGreen.ignoresSafeArea()

            Circle()
                .stroke(Theme.Colors.background.opacity(0.5), lineWidth: 2)
                .frame(width: markSize * 0.8, height: markSize * 0.8)
                .scaleEffect(played ? 2.1 : 0.9)
                .opacity(played ? 0 : (reduceMotion ? 0 : 0.8))
                .offset(y: lift)

            Image("LaunchMark")
                .resizable()
                .frame(width: markSize, height: markSize)
                .scaleEffect(played && !reduceMotion ? 0.9 : 1)
                .offset(y: lift)

            Text(verbatim: "Unlit")
                .font(.system(size: 44, weight: .semibold, design: .serif))
                .foregroundStyle(Theme.Colors.background)
                .opacity(played ? 1 : 0)
                .offset(y: markSize * 0.45 + (played || reduceMotion ? 0 : 14))
        }
        .accessibilityHidden(true)
        .task {
            withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.9, bounce: 0.15).delay(0.1)) {
                played = true
            }
            try? await Task.sleep(for: LaunchIntro.holdDuration(reduceMotion: reduceMotion))
            heldLongEnough = true
            finishIfPossible()
        }
        .onChange(of: flow, initial: true) {
            latestFlow = flow
            finishIfPossible()
        }
    }

    /// The launch screen reads the LaunchBackground colour's components as Display P3, so the same
    /// numbers in sRGB would visibly jump to a duller green when the intro takes over.
    private static let launchGreen = Color(.displayP3, red: 0x2F / 255, green: 0x5D / 255, blue: 0x50 / 255)

    private var lift: CGFloat { played && !reduceMotion ? -36 : 0 }

    private func finishIfPossible() {
        guard !finished, LaunchIntro.canFinish(flow: latestFlow, heldLongEnough: heldLongEnough) else { return }
        finished = true
        onFinished()
    }
}
