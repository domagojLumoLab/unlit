import SwiftUI

/// A short example SOS exchange for the "coach is ready" step: a craving, the coach typing, then
/// its reply appearing word by word as it does in SOS. Bubbles are styled like the SOS screen's.
struct CoachPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsQuestion = false
    @State private var showsTyping = false
    @State private var revealedWords = 0

    private let question = String(localized: "I really want a cigarette right now.",
                                  comment: "Example message to the coach in onboarding.")
    private let reply = String(localized: "That urge will pass, usually within a few minutes. Let's breathe together: in for four, hold, and slowly out. I'm right here.",
                               comment: "Example coach reply in onboarding.")
    private var words: [Substring] { reply.split(separator: " ") }

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            if showsQuestion {
                bubble(question, isCoach: false)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if showsTyping {
                TypingDots()
                    .padding(Theme.Spacing.m)
                    .background(Theme.Colors.card, in: .rect(cornerRadius: 18))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            if revealedWords > 0 {
                bubble(words.prefix(revealedWords).joined(separator: " "), isCoach: true)
                    .transition(.opacity)
            }
        }
        // Room for the whole exchange from the start, so nothing above moves.
        .frame(minHeight: 230, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Example: you write \(question) The coach answers: \(reply)"))
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            showsQuestion = true
            revealedWords = words.count
            return
        }
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(.spring(duration: 0.4)) { showsQuestion = true }
        try? await Task.sleep(for: .milliseconds(600))
        withAnimation(.easeOut(duration: 0.2)) { showsTyping = true }
        try? await Task.sleep(for: .milliseconds(1100))
        showsTyping = false
        for count in 1...words.count {
            guard !Task.isCancelled else { return }
            revealedWords = count
            try? await Task.sleep(for: .milliseconds(70))
        }
    }

    private func bubble(_ text: String, isCoach: Bool) -> some View {
        Text(text)
            .foregroundStyle(Theme.Colors.textPrimary)
            .padding(Theme.Spacing.m)
            .background(isCoach ? Theme.Colors.card : Theme.Colors.miniCard, in: .rect(cornerRadius: 18))
            .frame(maxWidth: .infinity, alignment: isCoach ? .leading : .trailing)
            .padding(isCoach ? .trailing : .leading, Theme.Spacing.xl)
    }
}

/// Three dots pulsing in turn, while the coach "writes".
private struct TypingDots: View {
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<3) { index in
                    Circle()
                        .fill(Theme.Colors.textSecondary)
                        .frame(width: 7, height: 7)
                        .opacity(0.3 + 0.7 * max(0, sin((t * 2 * .pi / 1.2) - Double(index) * 0.8)))
                }
            }
        }
    }
}
