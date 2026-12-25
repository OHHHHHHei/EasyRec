import Foundation

@main
struct ShortcutChecks {
    static func main() {
        let suite = "EasyRec.ShortcutChecks.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        var bindings = RecordingShortcut.load(from: store)
        precondition(bindings.map(\.label) == ["⌘⇧R", "⌘⇧E", "⌘⇧P"])

        bindings[0].key = "E"
        bindings[1].key = "R"
        RecordingShortcut.save(bindings, to: store)
        precondition(RecordingShortcut.load(from: store) == bindings)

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
