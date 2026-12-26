import Foundation

/// Capture options only. A preset never changes the selected input device, output folder or language.
struct RecordingPreset: Codable, Equatable {
    var quality: RecorderPreferences.Quality
    var framesPerSecond = 30
    var systemAudio = true
    var microphone = true
    var showsCursor = true
    var showMouseClicks = false
    var countdownSeconds = 0
    var autoHideToolbar = true
    var stopAfterMinutes = 0

    static var builtIns: [NamedPreset] {
        [
            NamedPreset(name: localized("会议", "Meeting"), options: .init(quality: .standard)),
            NamedPreset(
                name: localized("教程", "Tutorial"),
                options: .init(quality: .standard, showMouseClicks: true, countdownSeconds: 3)),
            NamedPreset(
                name: localized("高清录制", "High Quality"),
                options: .init(
                    quality: .high, framesPerSecond: 60, microphone: false, countdownSeconds: 3)),
        ]
    }
}

extension RecorderPreferences {
    var preset: RecordingPreset {
        get {
            RecordingPreset(
                quality: quality, framesPerSecond: framesPerSecond, systemAudio: systemAudio,
                microphone: microphone, showsCursor: showsCursor, showMouseClicks: showMouseClicks,
                countdownSeconds: countdownSeconds, autoHideToolbar: autoHideToolbar,
                stopAfterMinutes: stopAfterMinutes)
        }
        set {
            quality = newValue.quality
            framesPerSecond = newValue.framesPerSecond
            systemAudio = newValue.systemAudio
            microphone = newValue.microphone
            showsCursor = newValue.showsCursor
            showMouseClicks = newValue.showMouseClicks
            countdownSeconds = newValue.countdownSeconds
            autoHideToolbar = newValue.autoHideToolbar
            stopAfterMinutes = newValue.stopAfterMinutes
        }
    }
}

struct NamedPreset: Codable, Identifiable {
    let name: String
    let options: RecordingPreset
    var id: String { name }
}

struct SavedPresets {
    private let defaults: UserDefaults
    private static let key = "recordingPresets"
    private(set) var items: [NamedPreset] {
        didSet { defaults.set(try? PropertyListEncoder().encode(items), forKey: Self.key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items =
            defaults.data(forKey: Self.key).flatMap {
                try? PropertyListDecoder().decode([NamedPreset].self, from: $0)
            } ?? []
    }

    func named(_ name: String) -> NamedPreset? {
        items.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    mutating func save(_ options: RecordingPreset, as name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let preset = NamedPreset(name: name, options: options)
        items = [preset] + items.filter { $0.name.caseInsensitiveCompare(name) != .orderedSame }
    }

    mutating func remove(_ preset: NamedPreset) {
        items.removeAll { $0.id == preset.id }
    }
}
