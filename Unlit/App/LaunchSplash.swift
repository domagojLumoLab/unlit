import SwiftUI

/// The launch screen (Info.plist `UILaunchScreen`: the icon's green with its mark) carried into the
/// app so the switch is seamless, then faded out. It covers only the loading state and never holds
/// the app back: it starts fading as soon as the first real screen is ready.
struct LaunchSplash: View {
    /// True once the first real screen is on (the app left `.loading`).
    let ready: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gone = false

    var body: some View {
        if !gone {
            Color("LaunchBackground")
                .ignoresSafeArea()
                // Same image at its natural size, centred on the whole screen, as the system draws it.
                .overlay {
                    Image("LaunchMark")
                        .scaleEffect(ready && !reduceMotion ? 1.15 : 1)
                }
                .opacity(ready ? 0 : 1)
                .animation(.easeOut(duration: 0.45), value: ready)
                .allowsHitTesting(!ready)
                .accessibilityHidden(true)
                .task(id: ready) {
                    guard ready else { return }
                    try? await Task.sleep(for: .milliseconds(500))
                    gone = true
                }
        }
    }
}
