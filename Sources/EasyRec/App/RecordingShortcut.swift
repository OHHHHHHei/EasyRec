import Carbon
import Foundation

struct RecordingShortcut: Identifiable, Equatable {
    enum Action: String {
        case record, toolbar, pause, mute

        var title: String {
            switch self {
            case .record: return localized("开始／停止", "Start / Stop")
            case .toolbar: return localized("显示／隐藏", "Show / Hide")
            case .mute: return localized("麦克风静音", "Mute / Unmute")
            case .pause: return localized("暂停／继续", "Pause / Resume")
            }
        }
    }

    enum Modifiers: String, CaseIterable {
        case commandShift = "⌘⇧"
        case commandOption = "⌘⌥"
        case controlCommand = "⌃⌘"
        case controlShift = "⌃⇧"
        case controlOptionCommand = "⌃⌥⌘"

        var mask: UInt32 {
            switch self {
            case .commandShift: return UInt32(cmdKey | shiftKey)
            case .commandOption: return UInt32(cmdKey | optionKey)
            case .controlCommand: return UInt32(controlKey | cmdKey)
            case .controlShift: return UInt32(controlKey | shiftKey)
            case .controlOptionCommand: return UInt32(controlKey | optionKey | cmdKey)
            }
        }
    }

    static let keys = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".map(String.init)
    private static let keyCodes = [
        kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F,
        kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L,
        kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R,
        kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X,
        kVK_ANSI_Y, kVK_ANSI_Z, kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3,
        kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]

    let id: Action
    var modifiers: Modifiers = .commandShift
    var key: String

    var label: String { modifiers.rawValue + key }
    var keyCode: UInt32 { UInt32(Self.keyCodes[Self.keys.firstIndex(of: key)!]) }
    // Identify the physical combination, so swapping two actions reuses both registrations.
    var hotKeyID: UInt32 { (modifiers.mask << 8) | keyCode }

    static let defaults = [
        RecordingShortcut(id: .record, key: "R"),
        RecordingShortcut(id: .toolbar, key: "E"),
        RecordingShortcut(id: .pause, key: "P"),
        RecordingShortcut(id: .mute, key: "M"),
    ]

    static func load(from defaults: UserDefaults) -> [Self] {
        let saved = defaults.dictionary(forKey: "recordingShortcuts") as? [String: String] ?? [:]
        var result = Self.defaults.map { fallback in
            guard let label = saved[fallback.id.rawValue],
                let modifiers = Modifiers(rawValue: String(label.dropLast())),
                let key = keys.first(where: { $0 == label.suffix(1) })
            else { return fallback }
            return RecordingShortcut(id: fallback.id, modifiers: modifiers, key: key)
        }
        // Existing installations may already use the new default for another action.
        if let mute = result.firstIndex(where: { $0.id == .mute }) {
            let taken = Set(result.filter { $0.id != .mute }.map(\.hotKeyID))
            if taken.contains(result[mute].hotKeyID) {
                result[mute].modifiers =
                    Modifiers.allCases.first {
                        !taken.contains(
                            Self(id: .mute, modifiers: $0, key: result[mute].key).hotKeyID)
                    } ?? .commandShift
            }
        }
        return result
    }

    static func save(_ shortcuts: [Self], to defaults: UserDefaults) {
        defaults.set(
            Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.id.rawValue, $0.label) }),
            forKey: "recordingShortcuts")
    }
}
