import SwiftUI

struct RecorderSettings: View {
    @ObservedObject var recorder: RecorderModel
    @ObservedObject private var shortcuts = RecordingShortcuts.shared
    private enum Page: Int { case video, audio, screen, general }
    @ViewState private var page = Page.video
    @ViewState private var editingShortcuts = false
    @ViewState private var editingPresets = false
    @ViewState private var editingNames = false
    let chooseFolder: () -> Void

    var body: some View {
        Group {
            if editingPresets {
                ManagePresets(recorder: recorder) { editingPresets = false }
            } else if editingNames {
                RecordingNameSettings(draft: recorder.preferences.naming) { value in
                    if let value { recorder.preferences.naming = value }
                    editingNames = false
                }
            } else if editingShortcuts {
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
            Picker(localized("设置", "Settings"), selection: $page) {
                Text(localized("录制", "Record")).tag(Page.video)
                Text(localized("声音", "Sound")).tag(Page.audio)
                Text(localized("画面", "Screen")).tag(Page.screen)
                Text(localized("通用", "General")).tag(Page.general)
            }
            .labelsHidden().pickerStyle(.segmented).frame(maxWidth: .infinity)

            switch page {
            case .video: video
            case .audio: audio
            case .screen: screen
            case .general: general
            }
        }
    }

    private var video: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(localized("录制预设", "Preset"))
                Spacer()
                PresetChoices(recorder: recorder)
                Button {
                    editingPresets = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .help(localized("保存和管理预设", "Save and manage presets"))
                .accessibilityLabel(localized("管理预设", "Manage presets"))
            }
            Divider()
            Picker(localized("画质", "Quality"), selection: $recorder.preferences.quality) {
                Text(localized("高清", "High")).tag(RecorderPreferences.Quality.high)
                Text(localized("标准", "Standard")).tag(RecorderPreferences.Quality.standard)
                Text(localized("小体积", "Small")).tag(RecorderPreferences.Quality.compact)
            }
            .pickerStyle(.segmented)
            Text(
                localized(
                    "最长边 \(recorder.preferences.quality.rawValue) 像素 · H.264 / MP4",
                    "Up to \(recorder.preferences.quality.rawValue) px on the long edge · H.264 / MP4"
                )
            )
            .font(.caption).foregroundStyle(.secondary)
            Picker(localized("帧率", "Frame rate"), selection: $recorder.preferences.framesPerSecond)
            {
                Text("30 fps").tag(30)
                Text("60 fps").tag(60)
            }.pickerStyle(.segmented)
            Picker(
                localized("开始倒计时", "Countdown"), selection: $recorder.preferences.countdownSeconds
            ) {
                Text(localized("关闭", "Off")).tag(0)
                Text(localized("3 秒", "3 s")).tag(3)
                Text(localized("5 秒", "5 s")).tag(5)
            }.pickerStyle(.segmented)
            Divider()
            HStack {
                Toggle(
                    localized("定时停止", "Auto-stop"),
                    isOn: Binding(
                        get: { recorder.preferences.stopAfterMinutes > 0 },
                        set: { recorder.preferences.stopAfterMinutes = $0 ? 30 : 0 }
                    ))
                Spacer()
                if recorder.preferences.stopAfterMinutes > 0 {
                    TextField(
                        localized("分钟", "min"),
                        value: Binding(
                            get: { recorder.preferences.stopAfterMinutes },
                            set: { recorder.preferences.stopAfterMinutes = min(1440, max(1, $0)) }
                        ), format: .number.grouping(.never)
                    )
                    .frame(width: 46).multilineTextAlignment(.trailing)
                    Text(localized("分钟", "min"))
                    Stepper(
                        localized("分钟", "min"), value: $recorder.preferences.stopAfterMinutes,
                        in: 1...1440
                    )
                    .labelsHidden()
                }
            }.help(
                localized("只计算实际录制时长，暂停不计时", "Only recorded time counts. Pausing stops the timer."))
        }.toggleStyle(.switch)
    }

    private func option(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var audio: some View {
        VStack(alignment: .leading, spacing: 12) {
            option(
                localized("录制系统音", "Record system audio"), isOn: $recorder.preferences.systemAudio)
            option(localized("录制麦克风", "Record microphone"), isOn: $recorder.preferences.microphone)
            Divider()
            MicrophoneSettings(recorder: recorder)
        }.toggleStyle(.switch)
    }

    private var screen: some View {
        VStack(alignment: .leading, spacing: 12) {
            option(
                localized("录制时自动隐藏工具栏", "Auto-hide toolbar while recording"),
                isOn: $recorder.preferences.autoHideToolbar)
            option(localized("显示鼠标指针", "Show cursor"), isOn: $recorder.preferences.showsCursor)
            option(
                localized("高亮鼠标点击", "Highlight clicks"), isOn: $recorder.preferences.showMouseClicks
            )
            if #available(macOS 15.2, *) {
                Divider()
                option(
                    localized("记住上次框选区域", "Remember last region"), isOn: $recorder.rememberRegions
                )
                .help(
                    localized(
                        "关闭后清除自动记忆的选区，保留常用选区",
                        "Turn off to clear automatic selections and keep named regions."))
                option(
                    localized("显示选区外框", "Show region outline"),
                    isOn: $recorder.preferences.showsRegionOutline)
                Button(localized("框选录制区域…", "Select Region…")) { recorder.chooseContent(.region) }
            }
        }.toggleStyle(.switch)
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 13) {
            Picker(localized("语言", "Language"), selection: $recorder.preferences.language) {
                Text(localized("跟随系统", "System")).tag(AppLanguage.system)
                Text("简体中文").tag(AppLanguage.chinese)
                Text("English").tag(AppLanguage.english)
            }
            Button {
                editingShortcuts = true
            } label: {
                HStack {
                    Label(localized("全局快捷键", "Global Shortcuts"), systemImage: "keyboard")
                    Spacer()
                    Text(shortcuts.label(for: .record)).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !shortcuts.unavailable.isEmpty {
                Text(
                    localized("快捷键不可用：", "Unavailable shortcuts · ")
                        + shortcuts.unavailable.joined(separator: ", ")
                )
                .font(.system(size: 10)).foregroundStyle(.orange)
            }
            Button {
                editingNames = true
            } label: {
                HStack {
                    Label(localized("文件命名", "File Naming"), systemImage: "character.cursor.ibeam")
                    Spacer()
                    Text(recorder.preferences.naming.prefix).foregroundStyle(.secondary).lineLimit(
                        1)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(localized("保存位置", "Save Folder"), systemImage: "folder").fontWeight(
                        .medium)
                    Spacer()
                    if let space = recorder.space {
                        Text(space.label).font(.caption)
                            .foregroundStyle(space.isLow ? Color.orange : Color.secondary)
                    }
                }.task { await recorder.refreshSpace() }
                Text(recorder.outputDirectory.path)
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                    .lineLimit(2).textSelection(.enabled).help(recorder.outputDirectory.path)
                HStack {
                    Button(localized("选择文件夹…", "Choose Folder…"), action: chooseFolder)
                    Button(localized("打开文件夹", "Open Folder")) { recorder.openOutputDirectory() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            UpdateSettings()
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
                Button(action: close) {
                    Label(localized("返回", "Back"), systemImage: "chevron.left")
                }
                .buttonStyle(.plain)
                Spacer()
                Text(localized("全局快捷键", "Global Shortcuts")).fontWeight(.semibold)
            }
            Divider()
            ForEach($draft) { $binding in
                HStack {
                    Text(binding.id.title)
                    Spacer()
                    Picker(
                        localized("\(binding.id.title)的修饰键", "Modifiers for \(binding.id.title)"),
                        selection: $binding.modifiers
                    ) {
                        ForEach(RecordingShortcut.Modifiers.allCases, id: \.self) { modifiers in
                            Text(modifiers.rawValue).tag(modifiers)
                        }
                    }
                    .labelsHidden().frame(width: 80)
                    Picker(
                        localized("\(binding.id.title)的按键", "Key for \(binding.id.title)"),
                        selection: $binding.key
                    ) {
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
                Button(localized("恢复默认", "Reset to Defaults")) {
                    draft = RecordingShortcut.defaults
                }
                Spacer()
                Button(localized("保存", "Save")) {
                    error = shortcuts.apply(draft)
                    if error == nil { close() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .onChange(of: draft) { error = nil }
    }
}

private struct RecordingNameSettings: View {
    @ViewState var draft: RecordingName
    let close: (RecordingName?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    close(nil)
                } label: {
                    Label(localized("返回", "Back"), systemImage: "chevron.left")
                }.buttonStyle(.plain)
                Spacer()
                Text(localized("文件命名", "File Naming")).fontWeight(.semibold)
            }
            Divider()
            LabeledContent(localized("前缀", "Prefix")) {
                TextField("EasyRec", text: $draft.prefix)
            }
            Picker(localized("日期格式", "Date format"), selection: $draft.dateStyle) {
                Text(localized("紧凑日期与时间", "Compact date and time")).tag(
                    RecordingName.DateStyle.compact)
                Text(localized("日期与时间", "Date and time")).tag(RecordingName.DateStyle.readable)
                Text(localized("仅日期", "Date only")).tag(RecordingName.DateStyle.date)
                Text(localized("不添加日期", "No date")).tag(RecordingName.DateStyle.none)
            }
            if draft.validPrefix == nil {
                Text(
                    localized(
                        "请使用简短的前缀，不能以点开头或包含 / 和 :。",
                        "Enter a short prefix without a leading dot, slash or colon.")
                )
                .foregroundStyle(.orange)
            } else {
                Text(draft.filename(at: Date())).font(.caption).textSelection(.enabled)
                Text(localized("如有同名文件，将自动追加序号。", "Duplicate names get a numeric suffix."))
                    .foregroundStyle(.secondary).font(.caption)
            }
            Divider()
            HStack {
                Button(localized("恢复默认", "Reset to Defaults")) { draft = RecordingName() }
                Spacer()
                Button(localized("保存", "Save")) {
                    if let prefix = draft.validPrefix {
                        close(RecordingName(prefix: prefix, dateStyle: draft.dateStyle))
                    }
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(draft.validPrefix == nil)
            }
        }
    }
}
