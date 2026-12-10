import SwiftUI

/// Example notifications for the permission step: what will arrive, drawn like lock-screen banners
/// and dropping in one after another. Texts are the real ones where they are fixed (evening
/// reminder, milestone); the morning one is an example, since the real one is written each day.
struct NotificationPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    private struct Sample: Identifiable {
        let id: Int
        let time: String
        let title: String
        let body: String
    }

    private var samples: [Sample] {
        [
            Sample(id: 0, time: Self.time(hour: 8), title: MorningMessageScheduler.notificationTitle,
                   body: String(localized: "Day 3 smoke-free. One morning at a time, and this one is yours.",
                                comment: "Example of a morning notification shown before notifications are allowed.")),
            Sample(id: 1, time: String(localized: "Day 7", comment: "When an example milestone notification arrives."),
                   title: Milestone.week1.celebrationTitle,
                   body: String(localized: "Open Unlit and take a moment to celebrate it.")),
            Sample(id: 2, time: Self.time(hour: 20), title: MorningMessageScheduler.notificationTitle,
                   body: String(localized: "How was your day? Take a minute for your evening check-in.")),
        ]
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            ForEach(samples) { sample in
                if sample.id < shown {
                    banner(sample)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        // Room for all three from the start, so the text above never moves.
        .frame(minHeight: 260, alignment: .top)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Examples of the notifications Unlit sends"))
        .task {
            for index in 1...samples.count {
                try? await Task.sleep(for: .milliseconds(index == 1 ? 300 : 700))
                withAnimation(.spring(duration: 0.45, bounce: 0.2)) { shown = index }
            }
        }
    }

    private func banner(_ sample: Sample) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            Image("LaunchMark")
                .resizable()
                .scaledToFit()
                .padding(2)
                .frame(width: 38, height: 38)
                .background(Color("LaunchBackground"), in: .rect(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(sample.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: Theme.Spacing.s)
                    Text(sample.time).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
                Text(sample.body)
                    .font(.subheadline)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.Colors.textPrimary)
        }
        .padding(Theme.Spacing.m)
        .background(Theme.Colors.card, in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private static func time(hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}
