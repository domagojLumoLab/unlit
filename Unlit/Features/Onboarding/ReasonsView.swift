import SwiftUI

struct ReasonsView: View {
    let viewModel: OnboardingViewModel
    @FocusState private var focused: Int?
    private static let fieldCount = 3

    var body: some View {
        OnboardingPage(
            title: String(localized: "Why do you want to quit?"),
            subtitle: String(localized: "Add one to three reasons. We'll bring them back on harder days.")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<Self.fieldCount, id: \.self) { index in
                    TextField(
                        index == 0 ? String(localized: "My first reason") : String(localized: "Another reason (optional)"),
                        text: Binding(
                            get: { viewModel.reasonDrafts[index] },
                            set: { text in
                                // A multi-line field gets Return as a line break: it moves on instead.
                                guard text.contains("\n") else { return viewModel.setReasonText(text, at: index) }
                                viewModel.setReasonText(text.replacingOccurrences(of: "\n", with: ""), at: index)
                                focused = index + 1 < Self.fieldCount ? index + 1 : nil
                            }
                        ),
                        axis: .vertical
                    )
                    .warmField()
                    .focused($focused, equals: index)
                    .submitLabel(index + 1 < Self.fieldCount ? .next : .done)
                }
                HintText(String(localized: "Each reason needs 3 to 120 characters."))
                Label(String(localized: "Only you can see them. They stay on this iPhone."), systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.primary)
                    .padding(.top, Theme.Spacing.xs)
            }
        } footer: {
            PrimaryButton(title: String(localized: "Continue"), enabled: viewModel.canContinue(from: .reasons)) {
                viewModel.next(from: .reasons)
            }
        }
        .keyboardDoneButton()
    }
}
