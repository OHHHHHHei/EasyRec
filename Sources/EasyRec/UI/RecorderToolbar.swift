import SwiftUI

struct RecorderToolbar: View {
    @ObservedObject var recorder: RecorderModel
    @ObservedObject private var shortcuts = RecordingShortcuts.shared
    @ViewState private var showsSettings = false
    @ViewState private var showsMicrophone = false
    @ViewState private var showsIssue = false
    private var canConfigure: Bool { recorder.phase == .idle }

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                Image(systemName: "circle.grid.2x3.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary.opacity(0.55))
                    .frame(width: 8).help("拖动工具栏")
                HStack(spacing: 0) {
                    ToolbarTile(
                        recorder.selectedTarget == .region ? "区域" : "屏幕",
                        icon: recorder.selectedTarget == .region ? "viewfinder" : "display",
                        selected: recorder.selectedTarget == .display
                            || recorder.selectedTarget == .region
                    ) {
                        if recorder.selectedTarget == .region {
                            recorder.editRegion()
                        } else {
                            recorder.chooseContent(.display)
                        }
                    }
                    .help(recorder.selectedTarget == .region ? "调整当前录制区域" : "选择录制屏幕")
                    .contextMenu { screenChoices }
                    Menu {
                        screenChoices
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 16, height: 40).contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("选择屏幕或区域").help("录制整个屏幕或框选区域")
                }
                .disabled(!canConfigure)
                ToolbarTile("窗口", icon: "macwindow", selected: recorder.selectedTarget == .window) {
                    recorder.chooseContent(.window)
                }
                .disabled(!canConfigure).help("选择要录制的应用窗口")
                toolbarDivider
                ToolbarTile("系统音", icon: "waveform", selected: recorder.preferences.systemAudio) {
                    recorder.preferences.systemAudio.toggle()
                }
                .disabled(!canConfigure)
                .help(recorder.preferences.systemAudio ? "系统声音已开启，点击关闭" : "系统声音已关闭，点击开启")
                microphoneTile
                toolbarDivider
                Spacer(minLength: 0)
                recordButton
                Button {
                    showsSettings.toggle()
                } label: {
                    Image(systemName: showsSettings ? "gearshape.fill" : "gearshape")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 26, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.primary.opacity(0.8))
                .accessibilityLabel("设置").help("录制选项、快捷键与保存位置")
                .popover(isPresented: $showsSettings, arrowEdge: .bottom) {
                    RecorderSettings(recorder: recorder) {
                        showsSettings = false
                        let window = RecorderWindowController.shared.window
                        Task { await recorder.chooseOutputDirectory(in: window) }
                    }
                    .preferredColorScheme(.light)
                    .presentationBackground(.white)
                }
                Button {
                    RecorderWindowController.shared.hide()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 20, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel("隐藏工具栏")
                .help("\(shortcuts.label(for: .toolbar)) 显示／隐藏工具栏")
            }
            .frame(height: 44)
            statusLine.frame(height: 14).padding(.leading, 17).padding(.trailing, 4)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(
            width: RecorderAppearance.toolbarSize.width,
            height: RecorderAppearance.toolbarSize.height
        )
        .background { RecorderBackground() }
        .clipShape(RecorderAppearance.toolbarShape)
        .preferredColorScheme(.light)
        .onExitCommand { recorder.cancelPreparation() }
    }

    @ViewBuilder private var screenChoices: some View {
        Button("录制整个屏幕") { recorder.chooseContent(.display) }
        Button("框选区域…") { recorder.chooseContent(.region) }
    }

    private var microphoneTile: some View {
        let enabled = recorder.preferences.microphone && !recorder.isMicrophoneMuted
        let help =
            !recorder.phase.isBusy
            ? (enabled ? "麦克风已开启，点击关闭" : "麦克风已关闭，点击开启")
            : (recorder.preferences.microphone
                ? (enabled ? "麦克风静音" : "恢复麦克风") : "本次录制未开启麦克风")
        return ToolbarTile(
            recorder.isMicrophoneMuted ? "已静音" : "麦克风",
            icon: enabled ? "mic.fill" : "mic.slash", selected: enabled
        ) {
            if canConfigure {
                recorder.preferences.microphone.toggle()
            } else {
                Task { await recorder.toggleMicrophoneMute() }
            }
        }
        .disabled(!canConfigure && !recorder.canToggleMicrophone)
        .help(help)
        .accessibilityLabel(recorder.phase.isBusy ? help : "麦克风")
        .contextMenu {
            if canConfigure {
                Button("麦克风设备与音量…") { showsMicrophone = true }
            }
        }
        .popover(isPresented: $showsMicrophone) {
            MicrophoneSettings(recorder: recorder).padding(16).frame(width: 300)
                .preferredColorScheme(.light).presentationBackground(.white)
        }
    }

    private var toolbarDivider: some View {
        Rectangle().fill(.black.opacity(0.1))
            .frame(width: 1, height: 25).padding(.horizontal, 4)
    }

    private var recordButton: some View {
        Button {
            Task {
                await recorder.toggleRecording()
            }
        } label: {
            HStack(spacing: 6) {
                if recorder.phase == .starting || recorder.phase == .finishing
                    || recorder.phase == .pausing || recorder.phase == .switchingMicrophone
                    || recorder.phase == .requestingMicrophone
                {
                    ProgressView().controlSize(.mini).scaleEffect(0.8)
                } else {
                    Image(systemName: recorder.canStop ? "stop.fill" : "record.circle.fill")
                        .font(.system(size: 13))
                }
                Text(
                    recorder.phase == .countdown
                        ? "取消"
                        : recorder.phase == .stopFailed ? "重试" : recorder.canStop ? "停止" : "录制"
                )
                .font(.system(size: 12, weight: .semibold))
            }
            .frame(width: 76, height: 32).foregroundStyle(.white)
            .background(RecorderAppearance.recordColor, in: RoundedRectangle(cornerRadius: 9))
            .opacity(
                recorder.canStart || recorder.canStop || recorder.phase == .countdown ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!recorder.canStart && !recorder.canStop && recorder.phase != .countdown)
        .accessibilityLabel(
            recorder.phase == .countdown ? "取消倒计时" : recorder.canStop ? "停止并保存" : "开始录制"
        )
        .help(
            recorder.phase == .countdown
                ? "取消倒计时"
                : recorder.canStart || recorder.canStop
                    ? "\(shortcuts.label(for: .record)) 开始／停止录制" : "先选择屏幕或窗口")
    }

    private var statusLine: some View {
        HStack(spacing: 5) {
            if let issue = recorder.issue {
                Button {
                    showsIssue = true
                } label: {
                    Label("录制出现问题 · 查看详情", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain).help(issue)
                .popover(isPresented: $showsIssue, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(issue).textSelection(.enabled)
                        if recorder.recoveryDirectory != nil {
                            Button("打开录制片段") { recorder.revealRecovery() }
                        }
                        Button("知道了") {
                            showsIssue = false
                            recorder.issue = nil
                        }
                    }
                    .font(.system(size: 12)).padding(16).frame(width: 300)
                }
            } else {
                Circle()
                    .fill(
                        recorder.canStop
                            ? Color.red
                            : recorder.canStart || recorder.lastRecording != nil
                                ? Color.green : Color.secondary.opacity(0.55)
                    )
                    .frame(width: 4, height: 4)
                if recorder.canStart {
                    RecordingTargetSummary(recorder: recorder)
                } else {
                    Text(statusText).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if recorder.phase == .choosing || recorder.phase == .choosingRegion
                || recorder.phase == .countdown
            {
                Button("取消") { recorder.cancelPreparation() }.buttonStyle(.plain)
            } else if recorder.canStop {
                if recorder.canPause {
                    Button(recorder.phase == .paused ? "继续" : "暂停") {
                        Task { await recorder.togglePause() }
                    }
                    .buttonStyle(.plain).help("\(shortcuts.label(for: .pause)) 暂停／继续")
                }
                Text(
                    ByteCountFormatter.string(
                        fromByteCount: Int64(recorder.fileBytes), countStyle: .file)
                )
                .monospacedDigit()
            } else if recorder.canRetryExport {
                Button("重试保存") { Task { await recorder.retryExport() } }
                    .buttonStyle(.plain).foregroundStyle(RecorderAppearance.selectionColor)
            } else if let progress = recorder.exportProgress {
                ProgressView(value: progress).frame(width: 102).controlSize(.small)
            } else if recorder.lastRecording != nil && canConfigure && !recorder.canStart {
                Button("播放") { recorder.playRecording() }.buttonStyle(.plain)
                Button("文件") { recorder.revealRecording() }.buttonStyle(.plain)
            }
        }
        .font(.system(size: 10)).foregroundStyle(.secondary)
    }

    private var statusText: String {
        switch recorder.phase {
        case .choosing: return "选择要共享的屏幕或窗口…"
        case .choosingRegion: return "选择屏幕后拖动框选 · Esc 取消"
        case .choosingDestination: return "选择保存文件夹…"
        case .countdown: return "\(recorder.countdownRemaining) 秒后开始 · Esc 取消"
        case .requestingMicrophone: return "等待麦克风授权…"
        case .switchingMicrophone: return "正在切换麦克风…"
        case .starting: return "正在启动…"
        case .recording: return recorder.formattedDuration
        case .pausing: return "正在暂停…"
        case .paused: return "已暂停 · \(recorder.formattedDuration)"
        case .finishing: return recorder.savingStatus
        case .stopFailed: return "停止失败，请重试"
        case .idle:
            return recorder.lastRecording != nil ? "录制已保存" : "选择屏幕或窗口，开始录制"
        }
    }
}
