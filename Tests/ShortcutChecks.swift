import Foundation

@main
struct ShortcutChecks {
    static func main() {
        let suite = "EasyRec.ShortcutChecks.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        var bindings = RecordingShortcut.load(from: store)
        precondition(bindings.map(\.label) == ["⌘⇧R", "⌘⇧E", "⌘⇧P", "⌘⇧M"])

        bindings[0].key = "E"
        bindings[1].key = "R"
        RecordingShortcut.save(bindings, to: store)
        precondition(RecordingShortcut.load(from: store) == bindings)

        var legacy = Array(bindings.prefix(3))
        legacy[2].key = "M"
        RecordingShortcut.save(legacy, to: store)
        let migrated = RecordingShortcut.load(from: store)
        precondition(Array(migrated.prefix(3)) == legacy)
        precondition(Set(migrated.map(\.hotKeyID)).count == 4)
        precondition(migrated[3].id == .mute)

        var ids = Set<UInt32>()
        for modifiers in RecordingShortcut.Modifiers.allCases {
            for key in RecordingShortcut.keys {
                let binding = RecordingShortcut(id: .record, modifiers: modifiers, key: key)
                precondition(ids.insert(binding.hotKeyID).inserted)
                RecordingShortcut.save([binding], to: store)
                precondition(RecordingShortcut.load(from: store)[0] == binding)
            }
        }
        print("PASS: Shortcut defaults, swaps and \(ids.count) distinct saved combinations")
    }
}
