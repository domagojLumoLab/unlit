import Testing
@testable import Unlit

struct BlockPuzzleTests {
    /// A generator that always returns the same sequence, so trays are predictable.
    struct Fixed: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    static let single = PuzzlePiece(cells: [Cell(row: 0, column: 0)], colorIndex: 0)
    static let line3 = PuzzlePiece(cells: (0..<3).map { Cell(row: 0, column: $0) }, colorIndex: 1)

    static func puzzle(tray: [PuzzlePiece]) -> BlockPuzzle {
        var rng = Fixed(state: 1)
        var puzzle = BlockPuzzle(using: &rng)
        puzzle.tray = tray.map(Optional.some)
        return puzzle
    }

    @Test func newPuzzle_isEmptyWithThreePieces() {
        var rng = Fixed(state: 7)
        let puzzle = BlockPuzzle(using: &rng)
        #expect(puzzle.filled.isEmpty)
        #expect(puzzle.tray.count == 3)
        #expect(puzzle.tray.allSatisfy { $0 != nil })
        #expect(puzzle.linesCleared == 0)
    }

    @Test func canPlace_insideAndFree_only() {
        var puzzle = Self.puzzle(tray: [Self.line3, Self.single, Self.single])
        #expect(puzzle.canPlace(Self.line3, at: Cell(row: 0, column: 5)))
        #expect(!puzzle.canPlace(Self.line3, at: Cell(row: 0, column: 6)))
        #expect(!puzzle.canPlace(Self.line3, at: Cell(row: -1, column: 0)))
        puzzle.filled[Cell(row: 2, column: 3)] = 0
        #expect(!puzzle.canPlace(Self.line3, at: Cell(row: 2, column: 1)))
    }

    @Test func place_fillsCellsAndEmptiesTheTraySlot() {
        var puzzle = Self.puzzle(tray: [Self.line3, Self.single, Self.single])
        var rng = Fixed(state: 2)
        let cleared = puzzle.place(trayIndex: 0, at: Cell(row: 4, column: 2), using: &rng)
        #expect(cleared == 0)
        #expect(Set(puzzle.filled.keys) == [Cell(row: 4, column: 2), Cell(row: 4, column: 3), Cell(row: 4, column: 4)])
        #expect(puzzle.tray[0] == nil)
    }

    @Test func place_whereItDoesNotFit_changesNothing() {
        var puzzle = Self.puzzle(tray: [Self.line3, Self.single, Self.single])
        var rng = Fixed(state: 2)
        #expect(puzzle.place(trayIndex: 0, at: Cell(row: 0, column: 7), using: &rng) == nil)
        #expect(puzzle.filled.isEmpty)
        #expect(puzzle.tray[0] == Self.line3)
    }

    @Test func fullRowAndColumn_clearTogether() {
        var puzzle = Self.puzzle(tray: [Self.single, Self.single, Self.single])
        for column in 0..<8 where column != 3 { puzzle.filled[Cell(row: 5, column: column)] = 0 }
        for row in 0..<8 where row != 5 { puzzle.filled[Cell(row: row, column: 3)] = 0 }
        puzzle.filled[Cell(row: 0, column: 0)] = 0
        var rng = Fixed(state: 2)
        let cleared = puzzle.place(trayIndex: 0, at: Cell(row: 5, column: 3), using: &rng)
        #expect(cleared == 2)
        #expect(puzzle.linesCleared == 2)
        // Only the cell outside both lines stays.
        #expect(Set(puzzle.filled.keys) == [Cell(row: 0, column: 0)])
    }

    @Test func emptyTray_isRefilledWithThreeNewPieces() {
        var puzzle = Self.puzzle(tray: [Self.single])
        var rng = Fixed(state: 3)
        _ = puzzle.place(trayIndex: 0, at: Cell(row: 0, column: 0), using: &rng)
        #expect(puzzle.tray.count == 3)
        #expect(puzzle.tray.allSatisfy { $0 != nil })
    }

    /// No game over: when nothing in the tray fits, the board is cleared softly and play goes on.
    @Test func nothingFits_boardIsClearedInsteadOfGameOver() {
        var puzzle = Self.puzzle(tray: [Self.single, Self.line3])
        // A checkerboard: no line can be completed and no three free cells sit side by side.
        for row in 0..<8 {
            for column in 0..<8 where (row + column) % 2 == 1 { puzzle.filled[Cell(row: row, column: column)] = 0 }
        }
        var rng = Fixed(state: 4)
        // The single fills one hole; the line of three fits nowhere.
        _ = puzzle.place(trayIndex: 0, at: Cell(row: 0, column: 0), using: &rng)
        #expect(puzzle.hasMove)
        #expect(puzzle.softResets == 1)
        #expect(puzzle.filled.isEmpty)
    }

    @Test func everyShape_fitsOnAnEmptyBoard() {
        for shape in PuzzlePiece.shapes {
            #expect(shape.allSatisfy { (0..<8).contains($0.row) && (0..<8).contains($0.column) })
            #expect(!shape.isEmpty)
        }
    }
}
