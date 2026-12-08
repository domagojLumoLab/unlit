import SwiftUI

struct SmokingHabitsView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(
            title: String(localized: "Your smoking habits"),
            subtitle: String(localized: "Used only to show your progress and savings. It stays on your device.")
        ) {
            VStack(alignment: .leading, spacing: 16) {
                Stepper(
                    value: Binding(get: { viewModel.cigarettesPerDay }, set: { viewModel.setCigarettesPerDay($0) }),
                    in: OnboardingViewModel.cigarettesPerDayRange
                ) {
                    Text(String(localized: "Cigarettes per day: \(viewModel.cigarettesPerDay)"))
                }
                Stepper(
                    value: Binding(get: { viewModel.cigarettesPerPack }, set: { viewModel.setCigarettesPerPack($0) }),
                    in: OnboardingViewModel.cigarettesPerPackRange
                ) {
                    Text(String(localized: "Cigarettes per pack: \(viewModel.cigarettesPerPack)"))
                }
                HStack {
                    Text(String(localized: "Price per pack"))
                    Spacer()
                    TextField(
                        String(localized: "0.00", comment: "Placeholder for a price; use the local decimal separator."),
                        text: Binding(get: { viewModel.packPriceText }, set: { viewModel.setPackPriceText($0) })
                    )
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
                    .warmField()
                }
                HStack {
                    Text(String(localized: "Currency"))
                    Spacer()
                    Picker(
                        String(localized: "Currency"),
                        selection: Binding(get: { viewModel.currency }, set: { viewModel.setCurrency($0) })
                    ) {
                        ForEach(viewModel.availableCurrencies, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
                if !viewModel.habitsAreValid {
                    HintText(String(localized: "Between 1 and 100 a day, 1 to 50 in a pack, and a price above zero."))
                }
            }
            .foregroundStyle(Theme.Colors.textPrimary)
            .warmCard()
        } footer: {
            PrimaryButton(title: String(localized: "Continue"), enabled: viewModel.canContinue(from: .smokingHabits)) {
                viewModel.next(from: .smokingHabits)
            }
        }
        .keyboardDoneButton()
    }
}
