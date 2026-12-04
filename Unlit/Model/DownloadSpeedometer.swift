import Foundation

/// Download speed over the last few seconds and a debug line with size, speed and time left.
/// Used only by the DEBUG readout under the download progress.
struct DownloadSpeedometer {
    /// Samples older than this are dropped, so the speed follows the current connection.
    var window: TimeInterval = 5

    private var samples: [(time: Date, downloaded: Int64)] = []
    private(set) var latest: DownloadBytes?

    mutating func record(_ bytes: DownloadBytes, at time: Date) {
        // A new run (retry, resume) can start lower than before: old samples would give a wrong speed.
        if let last = samples.last, bytes.downloaded < last.downloaded { samples.removeAll() }
        samples.append((time, bytes.downloaded))
        samples.removeAll { time.timeIntervalSince($0.time) > window }
        latest = bytes
    }

    /// Bytes per second over the window, or nil until two samples at least a second apart exist.
    var bytesPerSecond: Double? {
        guard let first = samples.first, let last = samples.last else { return nil }
        let seconds = last.time.timeIntervalSince(first.time)
        guard seconds >= 1 else { return nil }
        return Double(last.downloaded - first.downloaded) / seconds
    }

    /// Seconds until the download ends at the current speed, or nil without a speed.
    var secondsLeft: Double? {
        guard let latest, let speed = bytesPerSecond, speed > 0 else { return nil }
        return Double(max(latest.total - latest.downloaded, 0)) / speed
    }

    /// For example "812 MB / 2,07 GB · 6,4 MB/s · 3 min 37 s left". Not localized: DEBUG only.
    var debugText: String? {
        guard let latest else { return nil }
        let size = ByteCountFormatter.string(fromByteCount: latest.downloaded, countStyle: .file)
            + " / " + ByteCountFormatter.string(fromByteCount: latest.total, countStyle: .file)
        guard let speed = bytesPerSecond else { return size + " · measuring speed…" }
        var text = size + " · " + ByteCountFormatter.string(fromByteCount: Int64(speed), countStyle: .file) + "/s"
        if let secondsLeft {
            let total = Int(secondsLeft.rounded())
            text += total >= 60 ? " · \(total / 60) min \(total % 60) s left" : " · \(total) s left"
        } else {
            text += " · stalled"
        }
        return text
    }
}
