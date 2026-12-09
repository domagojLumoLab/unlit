import Testing
@testable import Unlit

struct AppleCoachModelTests {
    struct StreamError: Error, Equatable {}

    private func snapshots(_ values: [String], thenThrow: Bool = false) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            for value in values { continuation.yield(value) }
            if thenThrow { continuation.finish(throwing: StreamError()) } else { continuation.finish() }
        }
    }

    private func collect(_ stream: AsyncThrowingStream<String, Error>) async throws -> [String] {
        var pieces: [String] = []
        for try await piece in stream { pieces.append(piece) }
        return pieces
    }

    @Test func pieces_growingSnapshots_yieldsSuffixes() async throws {
        let pieces = try await collect(SnapshotDeltas.pieces(snapshots(["Hi", "Hi there", "Hi there."])))
        #expect(pieces == ["Hi", " there", "."])
    }

    @Test func pieces_repeatedSnapshot_yieldsNothingNew() async throws {
        let pieces = try await collect(SnapshotDeltas.pieces(snapshots(["Hi", "Hi"])))
        #expect(pieces == ["Hi"])
    }

    @Test func pieces_rewrite_doesNotDuplicate() async throws {
        let pieces = try await collect(SnapshotDeltas.pieces(snapshots(["Hello", "Hi", "Hi you"])))
        #expect(pieces == ["Hello", " you"])
    }

    @Test func pieces_error_passesThrough() async {
        var pieces: [String] = []
        await #expect(throws: StreamError.self) {
            for try await piece in SnapshotDeltas.pieces(snapshots(["Hi"], thenThrow: true)) { pieces.append(piece) }
        }
        #expect(pieces == ["Hi"])
    }
}
