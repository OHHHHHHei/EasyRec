import SwiftUI

struct RecorderSettings: View {
    @ObservedObject var recorder: RecorderModel
    @ObservedObject private var shortcuts = RecordingShortcuts.shared
    @ViewState private var editingShortcuts = false
    let chooseFolder: () -> Void

    var body: some View {
        Group {
            if editingShortcuts {
                ShortcutSettings(shortcuts: shortcuts, draft: shortcuts.bindings) {
                    editingShortcuts = false
                }
            } else {
                recordingSettings
            }
        }
        .font(.system(size: 12)).controlSize(.small)
        .padding(18).frame(width: 304)
        .background(.white)
        .disabled(recorder.phase != .idle)
    }

    private var recordingSettings: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("设置").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("MP4").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Button("框选录制区域…") { recorder.chooseContent(.region) }
            if #available(macOS 15.2, *) {
                Toggle("记住上次框选区域", isOn: $recorder.rememberRegions)
                    .help("按显示器记住选区，关闭后清除已记住的区域")
            }
            Divider()
            HStack {
                Text("帧率")
                Spacer()
                Picker("帧率", selection: $recorder.preferences.framesPerSecond) {
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 152)
            }
            Picker("开始倒计时", selection: $recorder.preferences.countdownSeconds) {
                Text("关闭").tag(0)
                Text("3 秒").tag(3)
                Text("5 秒").tag(5)
            }
            .pickerStyle(.segmented)
            Toggle("显示鼠标指针", isOn: $recorder.preferences.showsCursor).toggleStyle(.switch)
            Toggle("录制时自动隐藏工具栏", isOn: $recorder.preferences.autoHideToolbar)
                .toggleStyle(.switch)
            MicrophoneSettings(recorder: recorder)
            Button {
                editingShortcuts = true
            } label: {
                HStack {
                    Label("全局快捷键", systemImage: "keyboard")
                    Spacer()
                    Text(shortcuts.label(for: .record)).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !shortcuts.unavailable.isEmpty {
                Text("快捷键不可用：" + shortcuts.unavailable.joined(separator: "、"))
                    .font(.system(size: 10)).foregroundStyle(.orange)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Label("保存位置", systemImage: "folder").fontWeight(.medium)
                Text(recorder.outputDirectory.path)
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                    .lineLimit(2).textSelection(.enabled).help(recorder.outputDirectory.path)
                HStack {
                    Button("选择文件夹…", action: chooseFolder)
                    Button("打开文件夹") { recorder.openOutputDirectory() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ShortcutSettings: View {
    @ObservedObject var shortcuts: RecordingShortcuts
    @ViewState var draft: [RecordingShortcut]
    let close: () -> Void
    @ViewState private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button(action: close) { Label("返回", systemImage: "chevron.left") }
                    .buttonStyle(.plain)
                Spacer()
                Text("全局快捷键").fontWeight(.semibold)
            }
            Divider()
            ForEach($draft) { $binding in
                HStack {
                    Text(binding.id.title)
                    Spacer()
                    Picker("\(binding.id.title)的修饰键", selection: $binding.modifiers) {
                        ForEach(RecordingShortcut.Modifiers.allCases, id: \.self) { modifiers in
                            Text(modifiers.rawValue).tag(modifiers)
                        }
                    }
                    .labelsHidden().frame(width: 80)
                    Picker("\(binding.id.title)的按键", selection: $binding.key) {
                        ForEach(RecordingShortcut.keys, id: \.self) { key in
                            Text(key).tag(key)
                        }
                    }
                    .labelsHidden().frame(width: 55)
                }
            }
            Text("⌘ Command　⇧ Shift　⌥ Option　⌃ Control")
                .font(.system(size: 10)).foregroundStyle(.secondary)
            if let error {
                Text(error).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button("恢复默认") { draft = RecordingShortcut.defaults }
                Spacer()
                Button("保存") {
                    error = shortcuts.apply(draft)
                    if error == nil { close() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .onChange(of: draft) { error = nil }
    }
}
