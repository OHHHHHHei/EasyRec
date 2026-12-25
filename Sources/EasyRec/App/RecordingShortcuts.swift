import AppKit
import Carbon

/// Carbon hot keys work while another app is active, without monitoring typed keys.
@MainActor
final class RecordingShortcuts: ObservableObject {
    static let shared = RecordingShortcuts()
    @Published private(set) var bindings = RecordingShortcut.load(from: .standard)
    @Published private(set) var unavailable: [String] = []
    private var registrations: [UInt32: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?

    func label(for action: RecordingShortcut.Action) -> String {
        bindings.first { $0.id == action }?.label ?? ""
    }

    func register() {
        guard handler == nil else { return }
        var event = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                var key = EventHotKeyID()
                let status = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil,
                    &key)
                guard status == noErr else { return status }
                guard key.signature == 0x4552_4331 else { return OSStatus(eventNotHandledErr) }
                let id = key.id
                Task { @MainActor in
                    switch RecordingShortcuts.shared.bindings.first(where: { $0.hotKeyID == id })?
                        .id
                    {
                    case .record: await RecorderModel.shared.toggleRecording()
                    case .mute: await RecorderModel.shared.toggleMicrophoneMute()
                    case .pause: await RecorderModel.shared.togglePause()
                    case .toolbar: RecorderWindowController.shared.toggle()
                    case nil: break
                    }
                }
                return noErr
            }, 1, &event, nil, &handler)
        guard handlerStatus == noErr else {
            unavailable = bindings.map(\.label)
            return
        }
        for binding in bindings {
            if let reference = register(binding) {
                registrations[binding.hotKeyID] = reference
            } else {
                unavailable.append(binding.label)
            }
        }
    }

    func apply(_ proposed: [RecordingShortcut]) -> String? {
        guard handler != nil else {
            return localized(
                "快捷键服务不可用，请重新打开 EasyRec。", "Shortcuts are unavailable. Reopen EasyRec.")
        }
        let ids = Set(proposed.map(\.hotKeyID))
        guard ids.count == proposed.count else {
            return localized("不同操作不能使用相同的快捷键。", "Choose a different shortcut for each action.")
        }

        // Keep the old bindings live until every new combination is available.
        var added: [UInt32: EventHotKeyRef] = [:]
        for binding in proposed where registrations[binding.hotKeyID] == nil {
            guard let reference = register(binding) else {
                for ref in added.values { UnregisterEventHotKey(ref) }
                return localized(
                    "\(binding.label) 不可用，请选择其他组合。",
                    "\(binding.label) is unavailable. Choose another combination.")
            }
            added[binding.hotKeyID] = reference
        }
        for (id, reference) in registrations where !ids.contains(id) {
            UnregisterEventHotKey(reference)
            registrations[id] = nil
        }
        registrations.merge(added) { _, new in new }
        bindings = proposed
        unavailable = []
        RecordingShortcut.save(bindings, to: .standard)
        return nil
    }

    private func register(_ binding: RecordingShortcut) -> EventHotKeyRef? {
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode, binding.modifiers.mask,
            EventHotKeyID(signature: 0x4552_4331, id: binding.hotKeyID),
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive), &reference)
        return status == noErr ? reference : nil
    }
}
