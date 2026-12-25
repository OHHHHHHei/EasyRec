import Foundation

@main
struct PreferencesChecks {
    static func main() {
        let name = "EasyRec.Tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        var settings = RecorderPreferences(defaults: defaults)
        precondition(settings.systemAudio && !settings.microphone && settings.showsCursor)
        precondition(!settings.showMouseClicks)
        precondition(settings.framesPerSecond == 30 && settings.countdownSeconds == 3)
        precondition(!settings.autoHideToolbar)
        precondition(settings.quality == .high && settings.remainingTime(after: 600) == nil)
        precondition(settings.language == .system)
        settings.language = .english
        AppLanguage.current = .english
        precondition(localized("录制", "Record") == "Record")
        AppLanguage.current = .chinese
        precondition(localized("录制", "Record") == "录制")
        settings.quality = .compact
        settings.stopAfterMinutes = 2
        precondition(settings.remainingTime(after: 31.5) == 88.5)
        precondition(settings.remainingTime(after: 120) == 0)
        precondition(settings.remainingTime(after: 120.25) == 0)
        var timer = RecordingTimer()
        precondition(timer.elapsed(at: 15) == 0)
        timer.resume(at: 20)
        timer.pause(at: 50)
        precondition(timer.elapsed(at: 500) == 30)
        timer.resume(at: 500)
        precondition(settings.remainingTime(after: timer.elapsed(at: 589)) == 1)
        precondition(settings.remainingTime(after: timer.elapsed(at: 590)) == 0)
        print("PASS: Auto-stop counts active intervals and excludes countdown and pauses")
        settings.autoHideToolbar = true
        settings.systemAudio = false
        settings.microphone = true
        settings.showsCursor = false
        settings.showMouseClicks = true
        settings.framesPerSecond = 60
        settings.countdownSeconds = 0
        settings.microphoneDeviceID = "test-external-microphone"
        let when = Date(timeIntervalSince1970: 0)
        precondition(settings.naming.filename(at: when).hasPrefix("EasyRec-"))
        settings.naming = RecordingName(prefix: "  我的演示  ", dateStyle: .none)
        precondition(settings.naming.filename(at: when) == "我的演示.mp4")
        for invalid in [
            "", "   ", "..", ".hidden", "name:bad", "one/two", "a\nb",
            String(repeating: "长", count: 80),
        ] {
            let unsafe = RecordingName(prefix: invalid, dateStyle: .none)
            precondition(unsafe.validPrefix == nil && unsafe.filename(at: when) == "EasyRec.mp4")
        }
        settings.naming = RecordingName(prefix: "Demo", dateStyle: .date)
        precondition(settings.naming.filename(at: when).count == 19)
        settings.naming.dateStyle = .readable
        precondition(settings.naming.filename(at: when).count == 28)
        print("PASS: Safe custom prefixes and date style options")
        settings.save(to: defaults)
        precondition(RecorderPreferences(defaults: defaults) == settings)
        defaults.set(1441, forKey: "stopAfterMinutes")
        defaults.set(0, forKey: "quality")
        defaults.set(120, forKey: "framesPerSecond")
        defaults.set(-1, forKey: "countdownSeconds")
        let restored = RecorderPreferences(defaults: defaults)
        precondition(restored.stopAfterMinutes == 0 && restored.quality == .high)
        precondition(restored.framesPerSecond == 30 && restored.countdownSeconds == 3)
        print("PASS: Preferences defaults, restart persistence, and supported options")
    }
}
