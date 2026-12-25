import Foundation

struct RecorderPreferences: Equatable {
    enum Quality: Int, CaseIterable {
        case high = 3840
        case standard = 1920
        case compact = 1280
    }

    var language = AppLanguage.system
    var quality = Quality.high
    var stopAfterMinutes = 0

    func remainingTime(after recorded: TimeInterval) -> TimeInterval? {
        guard stopAfterMinutes > 0 else { return nil }
        return max(0, Double(stopAfterMinutes * 60) - recorded)
    }

    var autoHideToolbar = false
    var systemAudio = true
    var microphone = false
    var showsCursor = true
    var showMouseClicks = false
    var framesPerSecond = 30
    var countdownSeconds = 3
    var microphoneDeviceID = ""

    init(defaults: UserDefaults = .standard) {
        language = AppLanguage.load(from: defaults)
        quality = Quality(rawValue: defaults.integer(forKey: "quality")) ?? .high
        let minutes = defaults.integer(forKey: "stopAfterMinutes")
        stopAfterMinutes = (0...1440).contains(minutes) ? minutes : 0
        autoHideToolbar = defaults.bool(forKey: "autoHideToolbar")
        microphoneDeviceID = defaults.string(forKey: "microphoneDeviceID") ?? ""
        systemAudio = defaults.object(forKey: "systemAudio") as? Bool ?? true
        microphone = defaults.bool(forKey: "microphone")
        showsCursor = defaults.object(forKey: "showsCursor") as? Bool ?? true
        showMouseClicks = defaults.bool(forKey: "showMouseClicks")
        framesPerSecond = defaults.integer(forKey: "framesPerSecond") == 60 ? 60 : 30
        let delay = defaults.object(forKey: "countdownSeconds") as? Int ?? 3
        countdownSeconds = [0, 3, 5].contains(delay) ? delay : 3
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(language.rawValue, forKey: "language")
        defaults.set(quality.rawValue, forKey: "quality")
        defaults.set(stopAfterMinutes, forKey: "stopAfterMinutes")
        defaults.set(autoHideToolbar, forKey: "autoHideToolbar")
        defaults.set(microphoneDeviceID, forKey: "microphoneDeviceID")
        defaults.set(systemAudio, forKey: "systemAudio")
        defaults.set(microphone, forKey: "microphone")
        defaults.set(showsCursor, forKey: "showsCursor")
        defaults.set(showMouseClicks, forKey: "showMouseClicks")
        defaults.set(framesPerSecond, forKey: "framesPerSecond")
        defaults.set(countdownSeconds, forKey: "countdownSeconds")
    }
}

/// Only count intervals with a running capture. Uptime is in seconds.
struct RecordingTimer {
    private var accumulated: TimeInterval = 0
    private var started: TimeInterval?

    mutating func resume(at time: TimeInterval) { started = time }

    mutating func pause(at time: TimeInterval) {
        accumulated = elapsed(at: time)
        started = nil
    }

    func elapsed(at time: TimeInterval) -> TimeInterval {
        accumulated + (started.map { time - $0 } ?? 0)
    }
}
