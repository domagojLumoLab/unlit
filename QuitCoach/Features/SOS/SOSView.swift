import Combine
import SwiftUI

/// SOS: calm breathing first, a short chat with the coach below it.
struct SOSView: View {
    let viewModel: SOSViewModel
    let breathing: BreathingViewModel
    @State private var draft = ""
    @State private var keystrokes = PassthroughSubject<String, Never>()
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            header
            if viewModel.crisisLine == nil { urgentHelpLink }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 24) {
                        BreathingView(viewModel: breathing)
                        chat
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
        .background(Color(.systemGroupedBackground))
        .task { viewModel.bindInput(keystrokes.eraseToAnyPublisher()) }
        .onChange(of: draft) { keystrokes.send(draft) }
        .onDisappear {
            breathing.stop()
            viewModel.cancelPending()
        }
    }

    /// Pinned under the header, so it stays reachable until the crisis card is open.
    private var urgentHelpLink: some View {
        Button(action: viewModel.showHelp) {
            Text("Need urgent help?")
                .font(.footnote)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 44)
    }

    /// Queued after any announcement still being spoken, so two in a row are both heard.
    static func announce(_ text: String) {
        var spoken = AttributedString(text)
        spoken.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(spoken).post()
    }

    private var header: some View {
        HStack {
            Text("Breathe with me")
                .font(.headline)
            Spacer()
            Button(action: viewModel.close) {
                Text("Close")
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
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
                Text("Short tips only for now. The full coach is not ready yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bubble(_ text: String, isCoach: Bool) -> some View {
        Text(text)
            .padding(12)
            .background(isCoach ? Color(.secondarySystemGroupedBackground) : Color.accentColor.opacity(0.15),
                        in: .rect(cornerRadius: 16))
            .frame(maxWidth: .infinity, alignment: isCoach ? .leading : .trailing)
            .accessibilityLabel(Text(isCoach ? "Coach: \(text)" : "You: \(text)"))
    }

    private func crisisCard(_ line: CrisisLine) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You are not alone")
                .font(.headline)
            Text(line.name)
            if let call = viewModel.crisisCallURL {
                Button { openURL(call) } label: {
                    Label(line.phone, systemImage: "phone.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Text(line.phone)
            }
            Link(destination: viewModel.helplineURL) {
                Text("Find a helpline in your country")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.thinMaterial, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .contain)
    }

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            if viewModel.coachReady {
                Text("Coach is ready")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                TextField(text: $draft, axis: .vertical) {
                    Text("Tell me what is going on")
                }
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .disabled(viewModel.isInputDisabled)
                Button {
                    viewModel.submit(draft)
                    draft = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.title)
                }
                .disabled(!viewModel.canSend(draft))
                .accessibilityLabel(Text("Send"))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}
