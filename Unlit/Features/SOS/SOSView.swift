import Combine
import SwiftUI

/// SOS: calm breathing first, the puzzle as another way through, and a short chat with the coach.
struct SOSView: View {
    let viewModel: SOSViewModel
    let breathing: BreathingViewModel
    @State private var draft = ""
    @State private var keystrokes = PassthroughSubject<String, Never>()
    @State private var showsPuzzle = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: Theme.Spacing.xl) {
                        BreathingView(viewModel: breathing)
                        puzzleButton
                        chat
                        if let line = viewModel.emergencyLine {
                            EmergencyCardView(line: line, callURL: viewModel.emergencyCallURL)
                        }
                        if let line = viewModel.crisisLine { crisisCard(line) }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: viewModel.streamingText) { proxy.scrollTo("end") }
                .onChange(of: viewModel.turns.count) { proxy.scrollTo("end") }
            }
            inputBar
        }
        .background(Theme.Colors.background.ignoresSafeArea())
        .keyboardDoneButton()
        .fullScreenCover(isPresented: $showsPuzzle) {
            BlockPuzzleView { showsPuzzle = false }
        }
        .task {
            viewModel.bindInput(keystrokes.eraseToAnyPublisher())
            viewModel.screenOpened()
        }
        .onChange(of: draft) { keystrokes.send(draft) }
        .onDisappear {
            breathing.stop()
            viewModel.cancelPending()
        }
    }

    /// Another way through the craving: a few calm minutes with a block puzzle.
    private var puzzleButton: some View {
        Button {
            breathing.stop()
            showsPuzzle = true
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Play a calming puzzle")
                        .font(.body.weight(.semibold))
                    Text("Keeps your mind busy for three minutes.")
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            } icon: {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.Colors.accentWarm)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.m)
            .background(Theme.Colors.card, in: .rect(cornerRadius: Theme.Radius.mini))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.Colors.textPrimary)
    }

    /// In the header, so it stays reachable until the crisis card is open.
    private var urgentHelpLink: some View {
        Button(action: viewModel.showHelp) {
            Text("Need urgent help?")
                .font(.footnote.weight(.medium))
                .padding(.horizontal, Theme.Spacing.m)
                .frame(minHeight: 32)
                .overlay(Capsule().strokeBorder(Theme.Colors.urgent.opacity(0.45)))
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.Colors.urgent)
    }

    /// Default priority: an ordinary turn must not cut off other speech. Several turns from one
    /// update arrive here as one string, so they never interrupt each other.
    static func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    private var header: some View {
        // In one row when it fits; at large text sizes stacked, so nothing breaks mid-word.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.m) {
                closeButton
                headerTitle.fixedSize()
                Spacer(minLength: 0)
                if viewModel.crisisLine == nil { urgentHelpLink.fixedSize() }
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                closeButton
                headerTitle
                if viewModel.crisisLine == nil { urgentHelpLink }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Spacing.screen)
        .padding(.vertical, Theme.Spacing.s)
    }

    private var headerTitle: some View {
        Text("Breathe with me")
            .font(.headline)
            .foregroundStyle(Theme.Colors.textPrimary)
    }

    private var closeButton: some View {
        Button(action: viewModel.close) {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.Colors.primary)
                .frame(width: 44, height: 44)
                .background(Theme.Colors.card, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Close"))
    }

    private var chat: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(viewModel.turns.enumerated()), id: \.offset) { _, turn in
                bubble(turn.text, isCoach: turn.role == .coach)
            }
            if viewModel.isStreaming {
                if viewModel.streamingText.isEmpty {
                    ProgressView().controlSize(.small)
                } else {
                    // Not announced token by token; VoiceOver reads the turn once it is final.
                    bubble(viewModel.streamingText, isCoach: true)
                        .accessibilityHidden(true)
                }
            }
            if !viewModel.aiAvailable {
                Text(viewModel.proMissing
                     ? String(localized: "Short tips for now. To talk it through with the AI coach, get Unlit Pro in Settings.")
                     : String(localized: "Short tips only for now. The full coach is not ready yet."))
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One tap sends the line, as if it had been typed. A strip over the text field, so the
    /// suggestions sit where the answer goes.
    private var quickReplies: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Spacing.s) {
                ForEach(viewModel.quickReplies, id: \.self) { text in
                    Button { viewModel.submit(text) } label: {
                        Text(text)
                            .font(.callout)
                            .foregroundStyle(Theme.Colors.primary)
                            .padding(.horizontal, Theme.Spacing.m)
                            .frame(minHeight: 40)
                            .background(Theme.Colors.card, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.Colors.primary.opacity(0.3)))
                            .frame(minHeight: 44)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.Spacing.screen)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Suggested messages"))
    }

    private func bubble(_ text: String, isCoach: Bool) -> some View {
        Text(text)
            .foregroundStyle(Theme.Colors.textPrimary)
            .padding(Theme.Spacing.m)
            .background(isCoach ? Theme.Colors.card : Theme.Colors.miniCard, in: .rect(cornerRadius: 18))
            .frame(maxWidth: .infinity, alignment: isCoach ? .leading : .trailing)
            .accessibilityLabel(Text(isCoach ? "Coach: \(text)" : "You: \(text)"))
    }

    private func crisisCard(_ line: CrisisLine) -> some View {
        CrisisCardView(line: line, callURL: viewModel.crisisCallURL, helplineURL: viewModel.helplineURL)
    }

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !viewModel.quickReplies.isEmpty {
                quickReplies.padding(.horizontal, -Theme.Spacing.screen)
            }
            if viewModel.coachReady {
                Text("Coach is ready")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            HStack(spacing: 12) {
                TextField(text: $draft, axis: .vertical) {
                    Text("Tell me what is going on")
                }
                .lineLimit(1...4)
                .warmField()
                .disabled(viewModel.isInputDisabled)
                Button {
                    viewModel.submit(draft)
                    draft = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.title)
                }
                .tint(Theme.Colors.primary)
                .disabled(!viewModel.canSend(draft))
                .accessibilityLabel(Text("Send"))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}
