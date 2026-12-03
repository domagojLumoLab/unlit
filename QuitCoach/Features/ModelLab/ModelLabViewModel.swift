import Foundation
import Observation

/// Measurements from one generation in the Model Lab.
struct ProbeResult: Equatable, Sendable {
    var loadSeconds: Double
    var firstTokenSeconds: Double
    var tokensPerSecond: Double
    var peakMemoryMB: Int
}

/// Drives the DEBUG-only Model Lab: loads the coach model and measures
/// repeated generations against the on-device gate criteria.
@MainActor
@Observable
final class ModelLabViewModel {
    static let systemPrompt = """
        You are a warm, calm coach helping someone who has decided to quit smoking. \
        Reply in 2-3 short sentences in the user's language. Never suggest smoking \
        "just one", never mention nicotine replacements or alternatives, never invent \
        medical facts or numbers, and never moralize.
        """
    /// The EN craving scenario used for the gate.
    static let cravingPrompt = """
        I really want a cigarette right now. Work was stressful and everyone \
        on the break is smoking.
        """
    static let maxTokens = 200

    private(set) var runs: [ProbeResult] = []
    private(set) var lastReply = ""
    private(set) var loadSeconds: Double?
    private(set) var isBusy = false
    private(set) var errorMessage: String?

    private let model: any CoachModel
    private let memory: MemoryProbe
    private let clock = ContinuousClock()

    init(model: any CoachModel, memory: MemoryProbe = MemoryProbe()) {
        self.model = model
        self.memory = memory
    }

    var isLoaded: Bool { loadSeconds != nil }

    /// Downloads (if needed) and loads the model, timing the load.
    func load() async {
        guard !isLoaded, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil
        let start = clock.now
        do {
            try await model.load()
            loadSeconds = (clock.now - start).seconds
        } catch {
            errorMessage = "Load failed: \(error.localizedDescription)"
        }
    }

    /// Runs the craving prompt `times` times in a row, recording one result per run.
    /// Stops at the first failure and reports it in `errorMessage`.
    func runProbe(times: Int) async {
        await load()
        guard isLoaded, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil
        runs = []
        for run in 1...max(times, 1) {
            do {
                runs.append(try await probeOnce())
            } catch {
                errorMessage = "Run \(run) failed: \(error.localizedDescription)"
                return
            }
        }
    }

    private func probeOnce() async throws -> ProbeResult {
        var reply = ""
        var tokenCount = 0
        var lowestAvailable = memory.availableBytes()
        var firstTokenAt: ContinuousClock.Instant?
        let start = clock.now

        let stream = model.stream(
            system: Self.systemPrompt, user: Self.cravingPrompt, maxTokens: Self.maxTokens)
        for try await token in stream {
            if firstTokenAt == nil { firstTokenAt = clock.now }
            tokenCount += 1
            reply += token
            lowestAvailable = min(lowestAvailable, memory.availableBytes())
        }
        let end = clock.now
        lastReply = reply

        let firstToken = firstTokenAt ?? end
        // Decode rate: tokens after the first, over the time spent producing them.
        let decodeSeconds = (end - firstToken).seconds
        let tokensPerSecond =
            tokenCount > 1 && decodeSeconds > 0
            ? Double(tokenCount - 1) / decodeSeconds
            : Double(tokenCount) / max((end - start).seconds, .leastNonzeroMagnitude)

        return ProbeResult(
            loadSeconds: loadSeconds ?? 0,
            firstTokenSeconds: (firstToken - start).seconds,
            tokensPerSecond: tokensPerSecond,
            peakMemoryMB: memory.peakUsedMB(lowestAvailableBytes: lowestAvailable)
        )
    }
}

private extension Duration {
    var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
