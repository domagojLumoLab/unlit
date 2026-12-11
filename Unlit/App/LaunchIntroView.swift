import SwiftUI

/// When the short intro after the system launch screen may go away.
enum LaunchIntro {
    /// When each part of the intro plays, in seconds from its start.
    enum Timing {
        /// The brown lung heals, from the bottom up.
        static let healStart = 0.15
        static let healEnd = 0.95
        /// The lungs lift to make room for the name.
        static let liftStart = 0.8
        /// The name is written one letter at a time.
        static let titleStart = 0.85
        static let letterStagger = 0.07
        static let letterDuration = 0.45
        static let titleEnd = titleStart + letterStagger * 4 + letterDuration
    }

    /// How long the intro plays before it may fade out. Long enough for the lung to heal and the
    /// name to be written, and no longer, so it never feels like a wait.
    static func holdDuration(reduceMotion: Bool) -> Duration {
        reduceMotion ? .milliseconds(700) : .milliseconds(Int((Timing.titleEnd + 0.15) * 1000))
    }

    /// The intro leaves only once the app knows which screen to show and the animation has played,
    /// so it never fades into a spinner and never cuts itself short.
    static func canFinish(flow: AppFlow, heldLongEnough: Bool) -> Bool {
        flow != .loading && heldLongEnough
    }
}

/// Picks up exactly where the launch screen leaves off (same colour, same mark, same place). Then
/// the brown, smoke-damaged lung heals into the same cream as its healthy twin, the lungs lift,
/// and the name is written beneath them.
struct LaunchIntroView: View {
    let flow: AppFlow
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var started = false
    @State private var healed = false
    @State private var lifted = false
    @State private var titleShown = false
    @State private var heldLongEnough = false
    @State private var finished = false
    /// The latest `flow`, kept in state: the `.task` closure holds a copy of this view made at
    /// launch, whose `flow` stays `.loading`, so after its sleep it must read this instead.
    @State private var latestFlow: AppFlow = .loading

    /// The launch mark's size in points (its @3x image is 495 px).
    private let markSize: CGFloat = 165
    private let title = Array("Unlit")

    var body: some View {
        ZStack {
            Self.launchGreen

            ZStack {
                Image("LaunchMark")
                    .resizable()
                // The mark is exactly symmetric, so its mirror image puts a healthy lung where the
                // brown one is; revealing it from the bottom up reads as the lung healing.
                Image("LaunchMark")
                    .resizable()
                    .scaleEffect(x: -1, y: 1)
                    .mask(alignment: .bottomTrailing) { healMask }
                    .opacity(reduceMotion && !healed ? 0 : 1)
            }
            .frame(width: markSize, height: markSize)
            .offset(y: lifted && !reduceMotion ? -36 : 0)

            HStack(spacing: 0) {
                ForEach(title.indices, id: \.self) { index in
                    Text(verbatim: String(title[index]))
                        .opacity(titleShown ? 1 : 0)
                        .offset(y: titleShown || reduceMotion ? 0 : 10)
                        .blur(radius: titleShown || reduceMotion ? 0 : 6)
                        .animation(letterAnimation(index), value: titleShown)
                }
            }
            .font(.system(size: 44, weight: .semibold, design: .serif))
            // Always the cream of the healthy lung: the green behind it is the same in light and
            // dark mode, so the theme's background colour (dark in dark mode) would vanish into it.
            .foregroundStyle(Self.cream)
            .offset(y: markSize * 0.45)
        }
        // Centred in the whole screen, like the launch screen's mark; centring inside the safe
        // area would drop it by half the difference between the top and bottom insets.
        .ignoresSafeArea()
        .accessibilityHidden(true)
        // The view exists while the system launch screen still covers it; starting then would play
        // most of the healing out of sight. Waiting for the scene to become active (and a beat for
        // the launch screen to fade) starts it once it can be seen.
        .task(id: scenePhase) {
            guard scenePhase == .active, !started else { return }
            started = true
            try? await Task.sleep(for: .milliseconds(250))
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.3)) { healed = true }
            } else {
                withAnimation(.easeInOut(duration: LaunchIntro.Timing.healEnd - LaunchIntro.Timing.healStart)
                    .delay(LaunchIntro.Timing.healStart)) { healed = true }
                withAnimation(.spring(duration: 0.7, bounce: 0.15).delay(LaunchIntro.Timing.liftStart)) { lifted = true }
            }
            titleShown = true
            try? await Task.sleep(for: LaunchIntro.holdDuration(reduceMotion: reduceMotion))
            heldLongEnough = true
            finishIfPossible()
        }
        .onChange(of: flow, initial: true) {
            latestFlow = flow
            finishIfPossible()
        }
    }

    /// Covers the right half of the mark, growing from the bottom with a soft top edge.
    private var healMask: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2)],
                       startPoint: .top, endPoint: .bottom)
            .frame(width: markSize / 2, height: healed || reduceMotion ? markSize * 1.25 : 0)
    }

    private func letterAnimation(_ index: Int) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.3) }
        return .easeOut(duration: LaunchIntro.Timing.letterDuration)
            .delay(LaunchIntro.Timing.titleStart + LaunchIntro.Timing.letterStagger * Double(index))
    }

    /// The launch screen reads the LaunchBackground colour's components as Display P3, so the same
    /// numbers in sRGB would visibly jump to a duller green when the intro takes over.
    private static let launchGreen = Color(.displayP3, red: 0x2F / 255, green: 0x5D / 255, blue: 0x50 / 255)
    /// The healthy lung's cream (0xF6F1E9), fixed whatever the colour scheme.
    private static let cream = Color(red: 0xF6 / 255, green: 0xF1 / 255, blue: 0xE9 / 255)

    private func finishIfPossible() {
        guard !finished, LaunchIntro.canFinish(flow: latestFlow, heldLongEnough: heldLongEnough) else { return }
        finished = true
        onFinished()
    }
}
