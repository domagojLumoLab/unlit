import SwiftUI

/// Crisis line and emergency number, reachable from the paywall without a subscription or network.
struct UrgentHelpSheet: View {
    let viewModel: PaywallViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("You don't have to get through this alone. Call one of these numbers.")
                        .foregroundStyle(.secondary)
                    EmergencyCardView(line: viewModel.emergencyLine, callURL: viewModel.emergencyCallURL)
                    CrisisCardView(line: viewModel.crisisLine, callURL: viewModel.crisisCallURL, helplineURL: viewModel.helplineURL)
                }
                .padding(24)
            }
            .navigationTitle(Text("Need help now?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
