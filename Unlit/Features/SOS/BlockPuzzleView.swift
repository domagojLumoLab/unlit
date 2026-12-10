import SwiftUI

/// The SOS puzzle: drag pieces onto the board for a few calm minutes while the craving passes.
/// No score pressure and no game over; after three minutes it asks how the craving is.
struct BlockPuzzleView: View {
    let onClose: () -> Void

    static let roundLength: TimeInterval = 180

    @State private var puzzle: BlockPuzzle
    @State private var startedAt = Date()
    @State private var roundOver = false
    @State private var boardFrame: CGRect = .zero
    @State private var drag: DragState?
    @State private var placedCount = 0
    @State private var clearedCount = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct DragState {
        var trayIndex: Int
        var location: CGPoint
    }

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        var generator = SystemRandomNumberGenerator()
        _puzzle = State(initialValue: BlockPuzzle(using: &generator))
    }

    private static let palette: [Color] = [
        Color(light: 0x2F5D50, dark: 0x9CCBB6),
        Color(light: 0xA8653A, dark: 0xC98A5B),
        Color(light: 0x6B8F71, dark: 0x8DB596),
        Color(light: 0xC9A15B, dark: 0xD9B877),
        Color(light: 0x7A6C99, dark: 0xA99BC9),
    ]

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            header
            Text("Fill a row or a column to clear it. There's no way to lose.")
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)
            board
            tray
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.screen)
        .background(Theme.Colors.background.ignoresSafeArea())
        .coordinateSpace(.named("puzzle"))
        .overlay { draggedPiece }
        .overlay { if roundOver { roundOverCard } }
        .sensoryFeedback(.impact(weight: .light), trigger: placedCount)
        .sensoryFeedback(.success, trigger: clearedCount)
        .task(id: startedAt) {
            try? await Task.sleep(for: .seconds(Self.roundLength))
            if !Task.isCancelled { withAnimation { roundOver = true } }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Theme.Spacing.m) {
            timer
            VStack(alignment: .leading, spacing: 2) {
                Text("Clear your head")
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text("\(puzzle.linesCleared) lines cleared")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            Button(action: onClose) { Text("Done") }
                .buttonStyle(.bordered)
                .tint(Theme.Colors.primary)
        }
    }

    /// A ring that empties over the three minutes.
    private var timer: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            let left = max(0, Self.roundLength - context.date.timeIntervalSince(startedAt))
            ZStack {
                Circle().stroke(Theme.Colors.track, lineWidth: 4)
                Circle()
                    .trim(from: 0, to: left / Self.roundLength)
                    .stroke(Theme.Colors.accentWarm, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: left)
                Text(Duration.seconds(left), format: .time(pattern: .minuteSecond))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .frame(width: 44, height: 44)
            .accessibilityElement()
            .accessibilityLabel(Text("Time left"))
            .accessibilityValue(Text(Duration.seconds(left), format: .units(allowed: [.minutes, .seconds])))
        }
    }

    // MARK: Board

    private var cellSize: CGFloat { boardFrame.width / CGFloat(BlockPuzzle.size) }

    private var board: some View {
        let preview = previewPlacement
        let lines = preview.map { puzzle.linesCompleted(by: $0.piece, at: $0.origin) }
        return Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<BlockPuzzle.size, id: \.self) { row in
                GridRow {
                    ForEach(0..<BlockPuzzle.size, id: \.self) { column in
                        let cell = Cell(row: row, column: column)
                        let isPreview = preview?.cells.contains(cell) ?? false
                        let willClear = (lines?.rows.contains(row) ?? false) || (lines?.columns.contains(column) ?? false)
                        RoundedRectangle(cornerRadius: 5)
                            .fill(fill(for: cell, preview: isPreview ? preview?.piece.colorIndex : nil))
                            .overlay {
                                if willClear, puzzle.filled[cell] != nil || isPreview {
                                    RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.35))
                                }
                            }
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .padding(6)
        .background(Theme.Colors.card, in: .rect(cornerRadius: 16))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("puzzle")).insetBy(dx: 6, dy: 6) } action: {
            boardFrame = $0
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Puzzle board, \(puzzle.filled.count) of 64 squares filled"))
    }

    private func fill(for cell: Cell, preview: Int?) -> Color {
        if let color = puzzle.filled[cell] { return Self.palette[color % Self.palette.count] }
        if let preview { return Self.palette[preview % Self.palette.count].opacity(0.45) }
        return Theme.Colors.track.opacity(0.6)
    }

    // MARK: Tray and dragging

    private var tray: some View {
        HStack(spacing: Theme.Spacing.l) {
            ForEach(0..<puzzle.tray.count, id: \.self) { index in
                ZStack {
                    if let piece = puzzle.tray[index], drag?.trayIndex != index {
                        pieceShape(piece, cell: 20)
                            .opacity(puzzle.fitsAnywhere(piece) ? 1 : 0.35)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 96)
                .contentShape(.rect)
                .gesture(dragGesture(index))
                .accessibilityElement()
                .accessibilityLabel(Text("Piece"))
                .accessibilityHint(Text("Drag onto the board."))
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: puzzle.tray.map { $0 == nil })
    }

    private func dragGesture(_ index: Int) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("puzzle"))
            .onChanged { value in
                guard puzzle.tray[index] != nil else { return }
                drag = DragState(trayIndex: index, location: value.location)
            }
            .onEnded { _ in
                defer { drag = nil }
                guard let placement = previewPlacement, let index = drag?.trayIndex else { return }
                var generator = SystemRandomNumberGenerator()
                let before = puzzle.softResets
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) {
                    if let cleared = puzzle.place(trayIndex: index, at: placement.origin, using: &generator) {
                        placedCount += 1
                        if cleared > 0 || puzzle.softResets > before { clearedCount += 1 }
                    }
                }
            }
    }

    /// The piece is drawn above the finger so it stays visible; this is its top-left corner.
    private func pieceTopLeft(_ piece: PuzzlePiece, at location: CGPoint) -> CGPoint {
        let width = CGFloat(piece.columns) * cellSize
        let height = CGFloat(piece.rows) * cellSize
        return CGPoint(x: location.x - width / 2, y: location.y - height - 40)
    }

    /// Where the dragged piece would land, when it fits there.
    private var previewPlacement: (piece: PuzzlePiece, origin: Cell, cells: Set<Cell>)? {
        guard let drag, let piece = puzzle.tray[drag.trayIndex], cellSize > 0 else { return nil }
        let topLeft = pieceTopLeft(piece, at: drag.location)
        let origin = Cell(
            row: Int(((topLeft.y - boardFrame.minY) / cellSize).rounded()),
            column: Int(((topLeft.x - boardFrame.minX) / cellSize).rounded()))
        guard puzzle.canPlace(piece, at: origin) else { return nil }
        let cells = Set(piece.cells.map { Cell(row: origin.row + $0.row, column: origin.column + $0.column) })
        return (piece, origin, cells)
    }

    @ViewBuilder
    private var draggedPiece: some View {
        if let drag, let piece = puzzle.tray[drag.trayIndex], cellSize > 0 {
            let topLeft = pieceTopLeft(piece, at: drag.location)
            pieceShape(piece, cell: cellSize - 3)
                .shadow(color: .black.opacity(0.2), radius: 8, y: 6)
                .position(
                    x: topLeft.x + CGFloat(piece.columns) * cellSize / 2,
                    y: topLeft.y + CGFloat(piece.rows) * cellSize / 2)
                .allowsHitTesting(false)
        }
    }

    private func pieceShape(_ piece: PuzzlePiece, cell: CGFloat) -> some View {
        let gap: CGFloat = 3
        return ZStack(alignment: .topLeading) {
            ForEach(Array(piece.cells.enumerated()), id: \.offset) { _, offset in
                RoundedRectangle(cornerRadius: cell * 0.2)
                    .fill(Self.palette[piece.colorIndex % Self.palette.count])
                    .frame(width: cell, height: cell)
                    .offset(x: CGFloat(offset.column) * (cell + gap), y: CGFloat(offset.row) * (cell + gap))
            }
        }
        .frame(
            width: CGFloat(piece.columns) * (cell + gap) - gap,
            height: CGFloat(piece.rows) * (cell + gap) - gap,
            alignment: .topLeading)
    }

    // MARK: End of the round

    private var roundOverCard: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: Theme.Spacing.l) {
                Text("Three minutes done")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text("Cravings usually fade within a few minutes. How is yours now?")
                    .font(.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                Button(action: onClose) {
                    Text("Better, back to SOS").frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(WarmPrimaryButtonStyle())
                Button {
                    withAnimation { roundOver = false }
                    startedAt = Date()
                } label: {
                    Text("Keep playing").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.Colors.primary)
            }
            .padding(Theme.Spacing.xl)
            .background(Theme.Colors.card, in: .rect(cornerRadius: Theme.Radius.card))
            .padding(Theme.Spacing.screen)
            .accessibilityAddTraits(.isModal)
        }
        .transition(.opacity)
    }
}
