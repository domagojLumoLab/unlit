import Combine
import SwiftUI

/// The evening check-in: a short note about the day and the coach's reply, revealed as it arrives.
struct CheckInView: View {
    let viewModel: CheckInViewModel
    @State private var draft = ""
    @State private var keystrokes = PassthroughSubject<String, Never>()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    prompt
                    MoodChips(
                        selected: viewModel.selectedMoods, isDisabled: viewModel.isInputDisabled,
                        toggle: viewModel.toggle)
                    input
                    reply
                    if viewModel.showsCrisisCard, let line = viewModel.crisisLine {
                        CrisisCardView(line: line, callURL: viewModel.crisisCallURL, helplineURL: viewModel.helplineURL)
                    } else {
                        urgentHelpLink
                    }
                    if let line = viewModel.emergencyLine {
                        EmergencyCardView(line: line, callURL: viewModel.emergencyCallURL)
                    }
                    if viewModel.saveFailed {
                        Text("Something could not be saved. Please try again.")
                            .font(.footnote)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.replyText) { proxy.scrollTo("end") }
        }
        .background(Theme.Colors.background.ignoresSafeArea())
        .navigationTitle(Text("Evening check-in"))
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
        .task {
            viewModel.bindInput(keystrokes.eraseToAnyPublisher())
            await viewModel.load()
            if draft.isEmpty { draft = viewModel.todayEntry?.text ?? "" }
            viewModel.screenOpened()
        }
        .onChange(of: draft) { keystrokes.send(draft) }
        .onDisappear { viewModel.cancelPending() }
    }

    private var prompt: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How was your day?")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.Colors.textPrimary)
            Text("Tap how you felt, add a few words if you like. A new note today replaces the one before it.")
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    private var input: some View {
        VStack(alignment: .trailing, spacing: 8) {
            TextField(text: $draft, axis: .vertical) {
                Text("Write a few words about today")
            }
            .lineLimit(3...8)
            .padding(Theme.Spacing.m)
            .background(Theme.Colors.card, in: .rect(cornerRadius: 18))
            .disabled(viewModel.isInputDisabled)

            // Side by side when it fits; at large text sizes or with long translations, stacked.
            ViewThatFits(in: .horizontal) {
                HStack {
                    counter
                    Spacer()
                    saveButton.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    counter
                    saveButton
                }
            }
        }
    }

    private var saveButton: some View {
        Button {
            Task { await viewModel.submit(draft) }
        } label: {
            Text("Save check-in")
        }
        .buttonStyle(WarmPrimaryButtonStyle())
        .disabled(!viewModel.canSubmit(draft))
    }

    /// Always in reach, as on the SOS screen.
    private var urgentHelpLink: some View {
        Button(action: viewModel.showHelp) {
            Text("Need urgent help?")
                .font(.footnote)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.Colors.textSecondary)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 44)
    }

    private var counter: some View {
        Text("\(viewModel.characterCount) / \(CheckInViewModel.maxLength)")
            .font(.footnote.monospacedDigit())
            .foregroundStyle(viewModel.isOverLimit ? Theme.Colors.urgent : Theme.Colors.textSecondary)
            .accessibilityLabel(
                viewModel.isOverLimit
                    ? Text("\(-viewModel.remaining) characters over the limit")
                    : Text("\(viewModel.remaining) characters left")
            )
    }

    @ViewBuilder
    private var reply: some View {
        if viewModel.isStreaming && viewModel.replyText.isEmpty {
            ProgressView().controlSize(.small)
        } else if !viewModel.replyText.isEmpty {
            Text(viewModel.replyText)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Theme.Colors.textPrimary)
                .background(Theme.Colors.card, in: .rect(cornerRadius: 18))
                // Not read token by token; the final reply is announced once it is complete.
                .accessibilityHidden(viewModel.isStreaming)
                .accessibilityLabel(Text("Coach: \(viewModel.replyText)"))
        }
        if !viewModel.aiAvailable {
            Text(viewModel.proMissing
                 ? String(localized: "Short replies for now. A personal reply comes with Unlit Pro, in Settings.")
                 : String(localized: "Short replies only for now. The full coach is not ready yet."))
                .font(.footnote)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }
}
