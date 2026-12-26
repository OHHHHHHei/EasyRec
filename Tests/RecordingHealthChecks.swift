import Foundation

@main
struct RecordingHealthChecks {
    static func main() {
        let mb: Int64 = 1_000_000
        func estimate(
            _ elapsed: Double, _ written: Int, _ free: Int64, _ stop: Double? = nil, tracks: Int = 0
        )
            -> RecordingEstimate?
        {
            RecordingEstimate(
                elapsed: elapsed, written: written * Int(mb),
                free: free * mb, audioTracks: tracks, stopIn: stop)
        }
        precondition(estimate(4, 4, 500) == nil)
        precondition(estimate(5, 0, 500) == nil)
        precondition(estimate(10, 20, 20)?.seconds == 0)
        precondition(estimate(10, 20, 1000)?.seconds == 245)
        precondition(estimate(10, 20, 1000, 95)?.seconds == 95)
        // 125 seconds of temporary stereo audio at 48 kHz and 16 bits takes 24 MB per track.
        precondition(estimate(125, 100, 348, tracks: 1)?.seconds == 125)
        precondition(estimate(125, 100, 396, tracks: 2)?.seconds == 125)
        precondition(estimate(125, 100, 140, tracks: 2)?.seconds == 0)
        precondition(estimate(125, 100, 324, 30, tracks: 2)?.seconds == 30)
        print("PASS: Export estimates include temporary audio per track and respect auto-stop")
        var timer = RecordingTimer()
        timer.resume(at: 0)
        timer.pause(at: 10)
        precondition(estimate(timer.elapsed(at: 110), 20, 1000)?.seconds == 245)
        timer.resume(at: 110)
        precondition(estimate(timer.elapsed(at: 120), 40, 980)?.seconds == 235)
        AppLanguage.current = .chinese
        precondition(estimate(10, 20, 20)?.label == "可录不足 1 分钟")
        AppLanguage.current = .english
        precondition(estimate(10, 20, 1000)?.label == "~4 min left")
        precondition(estimate(10, 1, 40000)?.label == "24+ hr left")
        print(
            "PASS: Remaining time accounts for active seconds, total segments, export space and timer"
        )

        var mic = RecordingMicrophone(deviceID: "original")
        precondition(!mic.connectionChanged(id: "other", connected: false))
        precondition(!mic.isMuted && mic.notice == nil)
        precondition(mic.connectionChanged(id: "original", connected: false))
        precondition(mic.notice == .disconnected && mic.isMuted)
        mic.toggleMute()
        precondition(mic.isMuted)
        precondition(!mic.connectionChanged(id: "replacement", connected: true))
        precondition(mic.deviceID == "original" && mic.notice == .disconnected)
        precondition(!mic.connectionChanged(id: "original", connected: true))
        precondition(mic.notice == .reconnected && mic.isMuted)
        mic.toggleMute()
        precondition(!mic.isMuted && mic.notice == nil)
        mic.toggleMute()
        precondition(!mic.connectionChanged(id: "original", connected: false))
        precondition(mic.isMuted && mic.notice == .disconnected)
        print(
            "PASS: Only the active microphone triggers a segment change and reconnect stays muted")
    }
}
