import Foundation
import Observation

/// Box breathing 4-4-4-4, four cycles. Needs no AI and no network, so it works in every state.
@MainActor
@Observable
final class BreathingViewModel {
    enum Phase: CaseIterable, Equatable {
        case breatheIn, holdFull, breatheOut, holdEmpty

        var title: String {
            switch self {
            case .breatheIn: String(localized: "Breathe in")
            case .holdFull, .holdEmpty: String(localized: "Hold")
            case .breatheOut: String(localized: "Breathe out")
            }
        }

        /// The circle is large after breathing in and stays large while holding that breath.
        var isExpanded: Bool { self == .breatheIn || self == .holdFull }
    }

    static let phaseSeconds = 4
    static let cycles = 4

    private(set) var phase: Phase?
    /// 1-based; 0 before the first start.
    private(set) var cycle = 0
    private(set) var secondsLeft = 0
    private(set) var isRunning = false
    private(set) var isFinished = false

    @ObservationIgnored private let sleep: @MainActor @Sendable (Duration) async throws -> Void
    @ObservationIgnored private var task: Task<Void, Never>?

    init(sleep: @escaping @MainActor @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.sleep = sleep
    }

    isolated deinit { task?.cancel() }

    func start() {
        task?.cancel()
        isRunning = true
        isFinished = false
        task = Task { await run() }
    }

    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
        phase = nil
        cycle = 0
        secondsLeft = 0
    }

    /// Runs the whole exercise; returns early when cancelled.
    func run() async {
        isRunning = true
        isFinished = false
        for current in 1...Self.cycles {
            cycle = current
            for step in Phase.allCases {
                phase = step
                for remaining in stride(from: Self.phaseSeconds, through: 1, by: -1) {
                    secondsLeft = remaining
                    do { try await sleep(.seconds(1)) } catch { return }
                }
            }
        }
        phase = nil
        secondsLeft = 0
        isRunning = false
        isFinished = true
    }
}
