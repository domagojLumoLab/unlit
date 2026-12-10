import SwiftUI

/// One-tap mood tags for the check-in, wrapped over as many lines as they need.
struct MoodChips: View {
    let selected: [Mood]
    let isDisabled: Bool
    let toggle: (Mood) -> Void

    var body: some View {
        FlowLayout(spacing: Theme.Spacing.s) {
            ForEach(Mood.allCases) { mood in
                chip(mood)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("How did you feel?"))
    }

    private func chip(_ mood: Mood) -> some View {
        let isOn = selected.contains(mood)
        return Button {
            toggle(mood)
        } label: {
            Text(mood.title)
                .font(.subheadline.weight(isOn ? .semibold : .regular))
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
                .frame(minHeight: 36)
                .foregroundStyle(isOn ? Theme.Colors.onPrimary : Theme.Colors.textPrimary)
                .background(isOn ? Theme.Colors.primary : Theme.Colors.card, in: .capsule)
                .overlay {
                    Capsule().strokeBorder(Theme.Colors.primary.opacity(isOn ? 0 : 0.35), lineWidth: 1)
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .animation(.snappy(duration: 0.2), value: isOn)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Lays children out left to right, starting a new line when the next one does not fit.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
