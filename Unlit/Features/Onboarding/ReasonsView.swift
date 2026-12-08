import SwiftUI

struct ReasonsView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(
            title: String(localized: "Why do you want to quit?"),
            subtitle: String(localized: "Add one to three reasons. We'll bring them back on harder days.")
        ) {
            VStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { index in
                    TextField(
                        index == 0 ? String(localized: "My first reason") : String(localized: "Another reason (optional)"),
                        text: Binding(
                            get: { viewModel.reasonDrafts[index] },
                            set: { viewModel.setReasonText($0, at: index) }
                        ),
                        axis: .vertical
                    )
                    .textFieldStyle(.roundedBorder)
                }
                HintText(String(localized: "Each reason needs 3 to 120 characters."))
            }
        } footer: {
            PrimaryButton(title: String(localized: "Continue"), enabled: viewModel.canContinue(from: .reasons)) {
                viewModel.next(from: .reasons)
            }
        }
        .keyboardDoneButton()
    }
}
