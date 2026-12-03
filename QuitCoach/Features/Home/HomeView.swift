import SwiftUI

/// Home: live progress, today's message and the SOS button. Shows `PreparationView` before the quit date.
struct HomeView: View {
    let viewModel: HomeViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if viewModel.isPreparing {
                    PreparationView(viewModel: viewModel)
                } else {
                    progress
                }
                Group {
                    if let message = viewModel.todayMessage {
                        Text(message.text)
                            .font(.body)
                            .multilineTextAlignment(.leading)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(.thinMaterial, in: .rect(cornerRadius: 20))
                if viewModel.saveFailed {
                    Text("Something could not be saved. Please try again.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button(action: viewModel.openSOS) {
                    Text("SOS")
                        .font(.title.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 72)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .accessibilityHint(Text("Opens help for a craving"))
                if !viewModel.isPreparing {
                    Button(action: viewModel.openSlip) {
                        Text("I smoked")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
            .padding(20)
        }
        .navigationTitle(Text("Home"))
    }

    private var progress: some View {
        let snapshot = viewModel.snapshot
        let money = snapshot.moneySaved.formatted(.currency(code: viewModel.profile.currencyCode))
        return VStack(spacing: 20) {
            VStack(spacing: 4) {
                let days = CountSentence.split(
                    String(localized: "\(snapshot.daysSmokeFree) days smoke-free", comment: "Shown as a large number with this text under it."),
                    count: snapshot.daysSmokeFree)
                Text(verbatim: days.number)
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text(verbatim: days.caption)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text(duration(hours: snapshot.hoursSmokeFree))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                stat(value: money, label: String(localized: "saved"))
                let notSmoked = CountSentence.split(
                    String(localized: "\(snapshot.cigarettesNotSmoked) cigarettes not smoked", comment: "Shown as a number with this text under it."),
                    count: snapshot.cigarettesNotSmoked)
                stat(value: notSmoked.number, label: notSmoked.caption)
            }
            if let fact = viewModel.nextFact {
                Button(action: viewModel.openRecoveryTimeline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Next milestone")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(fact.text(in: viewModel.language))
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(.thinMaterial, in: .rect(cornerRadius: 20))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stat(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title3.weight(.semibold)).minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(.thinMaterial, in: .rect(cornerRadius: 20))
    }

    private func duration(hours: Double) -> String {
        let total = Int(hours)
        return String(localized: "\(total / 24) d \(total % 24) h")
    }
}
