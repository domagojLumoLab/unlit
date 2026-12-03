#if DEBUG
import SwiftUI

/// DEBUG-only screen for the on-device gate: load the model, run the
/// craving prompt 20 times and read the measurements.
struct ModelLabView: View {
    @State var viewModel: ModelLabViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    controls
                    if let error = viewModel.errorMessage {
                        Text(error).foregroundStyle(.red)
                    }
                    resultsTable
                    lastReply
                }
                .padding()
            }
            .navigationTitle(Text(verbatim: "Model Lab"))
        }
    }

    private var controls: some View {
        HStack {
            Button { Task { await viewModel.load() } } label: { Text(verbatim: "Download and load") }
                .disabled(viewModel.isBusy || viewModel.isLoaded)
            Button { Task { await viewModel.runProbe(times: 20) } } label: { Text(verbatim: "20× test") }
                .disabled(viewModel.isBusy)
            if viewModel.isBusy { ProgressView() }
        }
        .buttonStyle(.borderedProminent)
    }

    private var resultsTable: some View {
        Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 6) {
            GridRow {
                Text(verbatim: "#")
                Text(verbatim: "Load s")
                Text(verbatim: "1st tok s")
                Text(verbatim: "tok/s")
                Text(verbatim: "Peak MB")
            }
            .font(.caption.bold())
            Divider()
            ForEach(Array(viewModel.runs.enumerated()), id: \.offset) { index, run in
                GridRow {
                    Text(verbatim: "\(index + 1)")
                    Text(run.loadSeconds, format: .number.precision(.fractionLength(1)))
                    Text(run.firstTokenSeconds, format: .number.precision(.fractionLength(2)))
                    Text(run.tokensPerSecond, format: .number.precision(.fractionLength(1)))
                    Text(verbatim: "\(run.peakMemoryMB)")
                }
                .font(.caption.monospacedDigit())
            }
        }
    }

    private var lastReply: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "Prompt: \(ModelLabViewModel.cravingPrompt)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(viewModel.lastReply.isEmpty ? "—" : viewModel.lastReply)
                .textSelection(.enabled)
        }
    }
}
#endif
