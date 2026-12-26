import Foundation

struct RecordingEstimate {
    let seconds: TimeInterval

    init?(elapsed: TimeInterval, written: Int, free: Int64, audioTracks: Int, stopIn: TimeInterval?)
    {
        guard elapsed >= 5, written > 0 else { return nil }
        // Budget temporary lossless audio at its uncompressed 48 kHz stereo, 16-bit rate.
        // Free space excludes existing parts, but the export still needs a copy.
        let audioRate = Double(audioTracks) * 48_000 * 2 * 2
        let available = max(0, Double(free) - Double(written) - audioRate * elapsed)
        let rate = 2 * Double(written) / elapsed + audioRate
        seconds = min(available / rate, stopIn ?? .infinity)
    }

    var label: String {
        if seconds < 60 { return localized("可录不足 1 分钟", "< 1 min left") }
        if seconds >= 86400 { return localized("可录 24 小时以上", "24+ hr left") }
        let total = Int(seconds / 60)
        let h = total / 60
        let m = total % 60
        if h == 0 { return localized("约可录 \(m) 分钟", "~\(m) min left") }
        if m == 0 { return localized("约可录 \(h) 小时", "~\(h) hr left") }
        return localized("约可录 \(h) 小时 \(m) 分钟", "~\(h) hr \(m) min left")
    }
}

/// Pin even the system default for this take. A replacement input must not
/// silently start capturing if the original headset is unplugged.
struct RecordingMicrophone {
    enum Notice {
        case disconnected, reconnected

        var title: String {
            switch self {
            case .disconnected: return localized("麦克风已断开", "Mic disconnected")
            case .reconnected: return localized("麦克风已重连，仍静音", "Mic reconnected, muted")
            }
        }

        var detail: String {
            switch self {
            case .disconnected:
                return localized("麦克风已断开，重连后可手动恢复。", "Mic disconnected. Reconnect it to unmute.")
            case .reconnected:
                return localized("麦克风已重连，点「恢复麦克风」继续录音。", "Mic reconnected. Unmute to record audio.")
            }
        }
    }

    let deviceID: String
    private(set) var isMuted = false
    private(set) var notice: Notice?

    /// Only close an active segment if it was actually using this input.
    mutating func connectionChanged(id: String, connected: Bool) -> Bool {
        guard deviceID == id else { return false }
        if connected {
            if notice == .disconnected { notice = .reconnected }
            return false
        }
        notice = .disconnected
        let wasEnabled = !isMuted
        isMuted = true
        return wasEnabled
    }

    mutating func toggleMute() {
        guard notice != .disconnected else { return }
        notice = nil
        isMuted.toggle()
    }
}
