import SwiftUI

struct PhaseView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(
            title: String(localized: "Where are you right now?"),
            subtitle: String(localized: "Both are fine. We'll start from wherever you are.")
        ) {
            VStack(spacing: 12) {
                choiceButton(
                    String(localized: "I've already quit"),
                    selected: isAlreadyQuit,
                    action: { viewModel.choosePhase(.alreadyQuit(since: viewModel.sinceDate)) }
                )
                choiceButton(
                    String(localized: "I'm quitting on a date"),
                    selected: isQuitOn,
                    action: { viewModel.choosePhase(.quitOn(viewModel.quitDate)) }
                )
            }
            if isAlreadyQuit {
                DatePicker(
                    String(localized: "When did you quit?"),
                    selection: Binding(
                        get: { viewModel.sinceDate },
                        set: { viewModel.choosePhase(.alreadyQuit(since: $0)) }
                    ),
                    in: viewModel.sinceDateRange,
                    displayedComponents: .date
                )
                HintText(String(localized: "Up to a year back is fine."))
            }
        } footer: {
            PrimaryButton(title: String(localized: "Continue"), enabled: viewModel.canContinue(from: .phase)) {
                viewModel.next(from: .phase)
            }
        }
    }

    private var isAlreadyQuit: Bool {
        if case .alreadyQuit = viewModel.choice { true } else { false }
    }

    private var isQuitOn: Bool {
        if case .quitOn = viewModel.choice { true } else { false }
    }

    private func choiceButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? OnboardingStyle.accent : .secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? OnboardingStyle.accent : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
