import Foundation
import Testing
@testable import Unlit

struct DownloadSpeedometerTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private let total: Int64 = 2_000_000_000

    @Test func speedAndTimeLeft_fromSamplesInWindow() {
        var meter = DownloadSpeedometer()
        meter.record(DownloadBytes(downloaded: 0, total: total), at: start)
        meter.record(DownloadBytes(downloaded: 20_000_000, total: total), at: start.addingTimeInterval(2))
        #expect(meter.bytesPerSecond == 10_000_000)
        #expect(meter.secondsLeft == 198)
        #expect(meter.debugText?.contains("3 min 18 s left") == true)
    }

    @Test func noSpeedUntilASecondHasPassed() {
        var meter = DownloadSpeedometer()
        meter.record(DownloadBytes(downloaded: 0, total: total), at: start)
        meter.record(DownloadBytes(downloaded: 5_000_000, total: total), at: start.addingTimeInterval(0.5))
        #expect(meter.bytesPerSecond == nil)
        #expect(meter.debugText?.hasSuffix("measuring speed…") == true)
    }

    @Test func oldSamplesLeaveTheWindow() {
        var meter = DownloadSpeedometer(window: 5)
        meter.record(DownloadBytes(downloaded: 0, total: total), at: start)
        meter.record(DownloadBytes(downloaded: 100_000_000, total: total), at: start.addingTimeInterval(10))
        meter.record(DownloadBytes(downloaded: 110_000_000, total: total), at: start.addingTimeInterval(12))
        #expect(meter.bytesPerSecond == 5_000_000)
    }

    @Test func lowerCountStartsOver() {
        var meter = DownloadSpeedometer()
        meter.record(DownloadBytes(downloaded: 500_000_000, total: total), at: start)
        meter.record(DownloadBytes(downloaded: 100_000_000, total: total), at: start.addingTimeInterval(1))
        #expect(meter.bytesPerSecond == nil)
    }

    @Test func stalledWhenNothingArrives() {
        var meter = DownloadSpeedometer()
        meter.record(DownloadBytes(downloaded: 100, total: total), at: start)
        meter.record(DownloadBytes(downloaded: 100, total: total), at: start.addingTimeInterval(2))
        #expect(meter.debugText?.hasSuffix("stalled") == true)
    }
}
