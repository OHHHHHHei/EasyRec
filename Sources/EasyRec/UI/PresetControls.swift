import SwiftUI

struct PresetChoices: View {
    @ObservedObject var recorder: RecorderModel

    var menuBar = false

    @ViewBuilder var body: some View {
        if menuBar {
            choices
        } else {
            Menu {
                choices
            } label: {
                Text(selected?.name ?? localized("自定义", "Custom"))
                    .lineLimit(1).truncationMode(.middle)
            }
            .disabled(recorder.phase != .idle)
            .help(localized("一键应用录制、声音和鼠标选项", "Apply recording, sound and cursor options"))
        }
    }

    private var selected: NamedPreset? {
        (recorder.savedPresets.items + RecordingPreset.builtIns).first {
            $0.options == recorder.preferences.preset
        }
    }

    @ViewBuilder private var choices: some View {
        let builtIns = RecordingPreset.builtIns
        let custom = recorder.savedPresets.items

        ForEach(builtIns) { item in
            choice(
                item,
                selected: selected?.name == item.name
                    && !custom.contains(where: { $0.options == recorder.preferences.preset }))
        }
        if !custom.isEmpty {
            Section(localized("我的预设", "My Presets")) {
                ForEach(custom) { item in
                    choice(
                        item,
                        selected: selected?.name == item.name
                            && item.options == recorder.preferences.preset)
                }
            }
        }
    }

    private func choice(_ item: NamedPreset, selected: Bool) -> some View {
        Button {
            recorder.preferences.preset = item.options
        } label: {
            if selected {
                Label(item.name, systemImage: "checkmark")
            } else {
                Text(item.name)
            }
        }
    }
}

struct ManagePresets: View {
    @ObservedObject var recorder: RecorderModel
    let close: () -> Void
    @ViewState private var name = ""

    var body: some View {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let exists = recorder.savedPresets.named(cleanName) != nil
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(action: close) {
                    Label(localized("返回", "Back"), systemImage: "chevron.left")
                }.buttonStyle(.plain)
                Spacer()
                Text(localized("我的预设", "My Presets")).fontWeight(.semibold)
            }
            Divider()
            Text(localized("保存当前设置", "Save current settings")).fontWeight(.medium)
            Text(
                localized(
                    "包括画质、帧率、声音开关、鼠标、倒计时、定时停止和自动隐藏。",
                    "Includes quality, frame rate, audio switches, cursor, countdown, auto-stop and auto-hide."
                )
            ).font(.caption).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            HStack {
                TextField(localized("预设名称", "Preset name"), text: $name)
                Button(exists ? localized("替换", "Replace") : localized("保存", "Save")) {
                    recorder.savedPresets.save(recorder.preferences.preset, as: cleanName)
                    name = ""
                }
                .disabled(cleanName.isEmpty)
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            if !recorder.savedPresets.items.isEmpty {
                Divider()
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(recorder.savedPresets.items) { preset in
                            HStack {
                                Button {
                                    recorder.preferences.preset = preset.options
                                    close()
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.name).lineLimit(1).truncationMode(.middle)
                                        Text(
                                            verbatim:
                                                "\(preset.options.quality.rawValue) px · \(preset.options.framesPerSecond) fps"
                                        )
                                        .font(.caption).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(
                                        Rectangle())
                                }.buttonStyle(.plain)
                                    .help(localized("应用预设", "Apply preset"))
                                Button {
                                    recorder.savedPresets.remove(preset)
                                } label: {
                                    Image(systemName: "trash")
                                }.buttonStyle(.plain).foregroundStyle(.secondary)
                                    .help(localized("删除预设", "Delete preset"))
                            }.frame(height: 42)
                        }
                    }
                }.frame(height: CGFloat(min(4, recorder.savedPresets.items.count)) * 42)
            }
        }
    }
}
