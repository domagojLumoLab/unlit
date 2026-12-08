import SwiftUI

struct QuitDateView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(
            title: String(localized: "Pick your quit date"),
            subtitle: String(localized: "Today, or any day in the next 60 days. You can change it later.")
        ) {
            DatePicker(
                String(localized: "Quit date"),
                selection: Binding(get: { viewModel.quitDate }, set: { viewModel.setQuitDate($0) }),
                in: viewModel.quitDateRange,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .warmCard()
        } footer: {
            PrimaryButton(title: String(localized: "Continue"), enabled: viewModel.canContinue(from: .quitDate)) {
                viewModel.next(from: .quitDate)
            }
        }
    }
}
