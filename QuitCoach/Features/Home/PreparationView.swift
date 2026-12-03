import SwiftUI

/// Before the quit date: countdown, "I smoked just now" with a trigger, and the top triggers so far.
struct PreparationView: View {
    let viewModel: HomeViewModel
    @State private var trigger: Trigger = .other

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 4) {
                let days = CountSentence.split(
                    String(localized: "\(viewModel.daysUntilQuit ?? 0) days until your quit date", comment: "Shown as a large number with this text under it."),
                    count: viewModel.daysUntilQuit ?? 0)
                Text(verbatim: days.number)
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text(verbatim: days.caption)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Noticing helps. What was it about?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Picker("Trigger", selection: $trigger) {
                    ForEach(Trigger.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                Button {
                    Task { await viewModel.logSmoke(trigger: trigger) }
                } label: {
                    Text("I smoked just now").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(16)
            .background(.thinMaterial, in: .rect(cornerRadius: 20))

            if !viewModel.topTriggers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your most common triggers")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(viewModel.topTriggers, id: \.trigger) { item in
                        HStack {
                            Text(item.trigger.title)
                            Spacer()
                            Text(item.count, format: .number).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial, in: .rect(cornerRadius: 20))
            }
        }
    }
}
