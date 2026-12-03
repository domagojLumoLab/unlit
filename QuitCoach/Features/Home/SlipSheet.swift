import SwiftUI

/// Logs a slip. Afterwards it shows the kind `eveningSlip` message and offers a new quit date.
struct SlipSheet: View {
    let viewModel: HomeViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var cigarettes = 1
    @State private var trigger: Trigger?
    @State private var date = Date()
    @State private var newQuitDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var isSaving = false

    var body: some View {
        Form {
            if let message = viewModel.slipMessage {
                Section {
                    Text(message)
                }
                Section {
                    DatePicker(
                        "New quit date", selection: $newQuitDate, in: viewModel.quitDateRange,
                        displayedComponents: .date
                    )
                    Button("Set a new quit date") {
                        Task {
                            if await viewModel.setNewQuitDate(newQuitDate) { dismiss() }
                        }
                    }
                }
                Section {
                    Button("Keep going") { dismiss() }
                }
            } else {
                Section {
                    Stepper(value: $cigarettes, in: HomeViewModel.cigarettesRange) {
                        Text("Cigarettes: \(cigarettes)")
                    }
                    DatePicker("When", selection: $date, in: ...viewModel.slipDateLimit)
                    Picker("Trigger (optional)", selection: $trigger) {
                        Text("None").tag(Trigger?.none)
                        ForEach(Trigger.allCases, id: \.self) { Text($0.title).tag(Trigger?.some($0)) }
                    }
                }
                Section {
                    Button("Save") {
                        isSaving = true
                        Task {
                            await viewModel.logSlip(cigarettes: cigarettes, trigger: trigger, date: date)
                            isSaving = false
                        }
                    }
                    .disabled(isSaving)
                }
                if viewModel.saveFailed {
                    Text("Something could not be saved. Please try again.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .navigationBarBackButtonHidden(isSaving)
        .navigationTitle(Text("I smoked"))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            viewModel.dismissSlipMessage()
            // Closed without a successful retry: drop a slip that was stored but never completed.
            Task { await viewModel.discardPendingSlip() }
        }
    }
}
