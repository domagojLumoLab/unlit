import Foundation

struct Cell: Hashable, Sendable {
    var row: Int
    var column: Int
}

/// A shape in the tray: cells relative to its top-left corner, and a color slot.
struct PuzzlePiece: Equatable, Sendable {
    let cells: [Cell]
    let colorIndex: Int

    var rows: Int { (cells.map(\.row).max() ?? 0) + 1 }
    var columns: Int { (cells.map(\.column).max() ?? 0) + 1 }

    /// The shapes pieces are drawn from: small and medium, so a calm game rarely gets stuck.
    static let shapes: [[Cell]] = {
        func shape(_ rows: [String]) -> [Cell] {
            rows.enumerated().flatMap { row, line in
                line.enumerated().compactMap { column, mark in mark == "#" ? Cell(row: row, column: column) : nil }
            }
        }
        return [
            shape(["#"]),
            shape(["##"]), shape(["#", "#"]),
            shape(["###"]), shape(["#", "#", "#"]),
            shape(["##", "##"]),
            shape(["##", "#."]), shape(["##", ".#"]), shape(["#.", "##"]), shape([".#", "##"]),
            shape(["####"]), shape(["#", "#", "#", "#"]),
            shape(["###", ".#."]), shape([".#.", "###"]),
            shape(["#..", "###"]), shape(["###", "..#"]),
            shape(["###", "###"]),
        ]
    }()

    static let colorCount = 5

    static func random(using generator: inout some RandomNumberGenerator) -> PuzzlePiece {
        PuzzlePiece(
            cells: shapes.randomElement(using: &generator) ?? [Cell(row: 0, column: 0)],
            colorIndex: Int.random(in: 0..<colorCount, using: &generator))
    }
}

/// A calm block-fitting puzzle for riding out a craving: drop pieces on an 8 × 8 board, full rows and
/// columns clear. There is no game over: when nothing fits, the board clears and play goes on.
struct BlockPuzzle: Sendable {
    static let size = 8

    /// Filled cells and their color slot.
    var filled: [Cell: Int] = [:]
    /// Three slots; a used piece leaves `nil` until all three are used.
    var tray: [PuzzlePiece?]
    private(set) var linesCleared = 0
    /// How often a stuck board was cleared to keep going.
    private(set) var softResets = 0

    init(using generator: inout some RandomNumberGenerator) {
        tray = (0..<3).map { _ in PuzzlePiece.random(using: &generator) }
    }

    func canPlace(_ piece: PuzzlePiece, at origin: Cell) -> Bool {
        piece.cells.allSatisfy { offset in
            let cell = Cell(row: origin.row + offset.row, column: origin.column + offset.column)
            return (0..<Self.size).contains(cell.row) && (0..<Self.size).contains(cell.column) && filled[cell] == nil
        }
    }

    func fitsAnywhere(_ piece: PuzzlePiece) -> Bool {
        for row in 0..<Self.size {
            for column in 0..<Self.size where canPlace(piece, at: Cell(row: row, column: column)) { return true }
        }
        return false
    }

    var hasMove: Bool { tray.contains { $0.map(fitsAnywhere) ?? false } }

    /// Rows and columns that a placement would clear, for highlighting while dragging.
    func linesCompleted(by piece: PuzzlePiece, at origin: Cell) -> (rows: Set<Int>, columns: Set<Int>) {
        var board = Set(filled.keys)
        for offset in piece.cells { board.insert(Cell(row: origin.row + offset.row, column: origin.column + offset.column)) }
        let rows = Set((0..<Self.size).filter { row in (0..<Self.size).allSatisfy { board.contains(Cell(row: row, column: $0)) } })
        let columns = Set((0..<Self.size).filter { column in (0..<Self.size).allSatisfy { board.contains(Cell(row: $0, column: column)) } })
        return (rows, columns)
    }

    /// Places the tray piece with its top-left corner at `origin`. Returns the lines cleared, or `nil`
    /// (changing nothing) when the slot is empty or the piece does not fit there.
    @discardableResult
    mutating func place(trayIndex: Int, at origin: Cell, using generator: inout some RandomNumberGenerator) -> Int? {
        guard tray.indices.contains(trayIndex), let piece = tray[trayIndex], canPlace(piece, at: origin) else { return nil }
        let lines = linesCompleted(by: piece, at: origin)
        for offset in piece.cells {
            filled[Cell(row: origin.row + offset.row, column: origin.column + offset.column)] = piece.colorIndex
        }
        filled = filled.filter { !lines.rows.contains($0.key.row) && !lines.columns.contains($0.key.column) }
        let cleared = lines.rows.count + lines.columns.count
        linesCleared += cleared
        tray[trayIndex] = nil
        if tray.allSatisfy({ $0 == nil }) {
            tray = (0..<3).map { _ in PuzzlePiece.random(using: &generator) }
        }
        if !hasMove {
            filled = [:]
            softResets += 1
        }
        return cleared
    }
}
