import SwiftUI

/// Optional step: when the person usually wants a cigarette. Several can be picked; morning tips use them.
struct TriggersView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(
            title: String(localized: "When do you usually want a cigarette?"),
            subtitle: String(localized: "Pick as many as you like. Your morning tips will be about these moments.")
        ) {
            VStack(spacing: 10) {
                ForEach(OnboardingViewModel.offeredTriggers, id: \.self) { trigger in
                    let picked = viewModel.triggers.contains(trigger)
                    Button {
                        viewModel.toggleTrigger(trigger)
                    } label: {
                        HStack {
                            Text(trigger.title).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(picked ? OnboardingStyle.accent : .secondary)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)
                        .background(.quaternary.opacity(picked ? 0.8 : 0.4), in: .rect(cornerRadius: 12))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
                HintText(String(localized: "Optional. You can skip this step."))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } footer: {
            PrimaryButton(title: String(localized: "Continue")) {
                viewModel.next(from: .triggers)
            }
        }
    }
}
