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
                    .frame(width: 8).help(localized("拖动工具栏", "Drag toolbar"))
                HStack(spacing: 0) {
                    ToolbarTile(
                        recorder.selectedTarget == .region
                            ? localized("区域", "Region") : localized("屏幕", "Screen"),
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
                    .help(
                        recorder.selectedTarget == .region
                            ? localized("调整当前录制区域", "Adjust current region")
                            : localized("选择录制屏幕", "Choose a screen")
                    )
                    .contextMenu { screenChoices }
                    Menu {
                        screenChoices
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 16, height: 40).contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel(localized("选择屏幕或区域", "Choose screen or region")).help(
                        localized("录制整个屏幕或框选区域", "Capture a whole screen or select a region"))
                }
                .disabled(!canConfigure)
                ToolbarTile(
                    localized("窗口", "Window"), icon: "macwindow",
                    selected: recorder.selectedTarget == .window
                ) {
                    recorder.chooseContent(.window)
                }
                .disabled(!canConfigure).help(
                    localized("选择要录制的应用窗口", "Choose an application window"))
                toolbarDivider
                ToolbarTile(
                    localized("系统音", "System"), icon: "waveform",
                    selected: recorder.preferences.systemAudio
                ) {
                    recorder.preferences.systemAudio.toggle()
                }
                .disabled(!canConfigure)
                .overlay(alignment: .bottom) {
                    if recorder.phase == .recording, let meter = recorder.systemMeter {
                        AudioLevelBar(meter: meter)
                    }
                }
                .help(
                    recorder.preferences.systemAudio
                        ? localized("系统声音已开启，点击关闭", "System audio on. Click to turn off.")
                        : localized("系统声音已关闭，点击开启", "System audio off. Click to turn on."))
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
                .disabled(!canConfigure)
                .accessibilityLabel(localized("设置", "Settings")).help(
                    localized("录制选项、快捷键与保存位置", "Recording options, shortcuts and save folder")
                )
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
                .accessibilityLabel(localized("隐藏工具栏", "Hide toolbar"))
                .help(
                    localized(
                        "\(shortcuts.label(for: .toolbar)) 显示／隐藏工具栏",
                        "\(shortcuts.label(for: .toolbar)) Show or hide toolbar"))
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
        .onChange(of: recorder.phase) {
            if !canConfigure {
                showsSettings = false
                showsMicrophone = false
            }
        }
    }

    @ViewBuilder private var screenChoices: some View {
        Button(localized("录制整个屏幕", "Record Entire Screen")) { recorder.chooseContent(.display) }
        if #available(macOS 15.2, *) {
            Button(localized("框选区域…", "Select Region…")) { recorder.chooseContent(.region) }
        }
    }

    private var microphoneTile: some View {
        let enabled = recorder.preferences.microphone && !recorder.isMicrophoneMuted
        let help =
            !recorder.phase.isBusy
            ? (enabled
                ? localized("麦克风已开启，点击关闭", "Microphone on. Click to turn off.")
                : localized("麦克风已关闭，点击开启", "Microphone off. Click to turn on."))
            : (recorder.preferences.microphone
                ? (enabled
                    ? localized("麦克风静音", "Mute microphone")
                    : localized("恢复麦克风", "Unmute Microphone"))
                : localized("本次录制未开启麦克风", "Microphone was off when recording started"))
        return ToolbarTile(
            recorder.isMicrophoneMuted ? localized("已静音", "Muted") : localized("麦克风", "Mic"),
            icon: enabled ? "mic.fill" : "mic.slash", selected: enabled
        ) {
            if canConfigure {
                recorder.preferences.microphone.toggle()
            } else {
                Task { await recorder.toggleMicrophoneMute() }
            }
        }
        .disabled(!canConfigure && !recorder.canToggleMicrophone)
        .overlay(alignment: .bottom) {
            if recorder.phase == .recording, let meter = recorder.micMeter {
                AudioLevelBar(meter: meter)
            }
        }
        .help(
            recorder.microphoneNotice?.detail
                ?? (recorder.canToggleMicrophone ? "\(shortcuts.label(for: .mute)) \(help)" : help)
        )
        .accessibilityLabel(
            recorder.microphoneNotice?.detail
                ?? (recorder.phase.isBusy ? help : localized("麦克风", "Mic"))
        )
        .contextMenu {
            if canConfigure {
                Button(localized("麦克风设备与音量…", "Microphone and Input Level…")) {
                    showsMicrophone = true
                }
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
        let enabled =
            recorder.canStart || recorder.canRecordAgain || recorder.canStop
            || recorder.phase == .countdown
        return Button {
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
                } else if recorder.canRecordAgain {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 12))
                } else {
                    Image(systemName: recorder.canStop ? "stop.fill" : "record.circle.fill")
                        .font(.system(size: 13))
                }
                Text(
                    recorder.phase == .countdown
                        ? localized("取消", "Cancel")
                        : recorder.canRecordAgain
                            ? localized("再录", "Again")
                            : recorder.phase == .stopFailed
                                ? localized("重试", "Retry")
                                : recorder.canStop
                                    ? localized("停止", "Stop") : localized("录制", "Record")
                )
                .font(.system(size: 12, weight: .semibold))
            }
            .frame(width: 76, height: 32).foregroundStyle(.white)
            .background(RecorderAppearance.recordColor, in: RoundedRectangle(cornerRadius: 9))
            .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(
            recorder.phase == .countdown
                ? localized("取消倒计时", "Cancel Countdown")
                : recorder.canRecordAgain
                    ? recorder.recordAgainTitle
                    : recorder.canStop
                        ? localized("停止并保存", "Stop and Save") : localized("开始录制", "Start Recording")
        )
        .help(
            recorder.phase == .countdown
                ? localized("取消倒计时", "Cancel Countdown")
                : recorder.canRecordAgain
                    ? recorder.recordAgainTitle
                    : recorder.canStart || recorder.canStop
                        ? localized(
                            "\(shortcuts.label(for: .record)) 开始／停止录制",
                            "\(shortcuts.label(for: .record)) Start or stop recording")
                        : localized("先选择屏幕或窗口", "Choose a screen or window first"))
    }

    private var statusLine: some View {
        HStack(spacing: 5) {
            if let issue = recorder.issue {
                Button {
                    showsIssue = true
                } label: {
                    Label(
                        localized("录制出现问题 · 查看详情", "Recording issue · Details"),
                        systemImage: "exclamationmark.circle"
                    )
                    .foregroundStyle(.orange)
                }
                .buttonStyle(.plain).help(issue)
                .popover(isPresented: $showsIssue, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(issue).textSelection(.enabled)
                        if recorder.recoveryDirectory != nil {
                            Button(localized("打开录制片段", "Open Segments")) {
                                recorder.revealRecovery()
                            }
                        }
                        Button(localized("知道了", "OK")) {
                            showsIssue = false
                            recorder.issue = nil
                        }
                    }
                    .font(.system(size: 12)).padding(16).frame(width: 300)
                }
            } else if canConfigure && !recorder.canStart && recorder.lastRecording == nil
                && !recorder.recoveries.isEmpty
            {
                RecordingRecoveryButton(recorder: recorder)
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
                    if recorder.preferences.stopAfterMinutes > 0 {
                        Label(
                            localized(
                                "\(recorder.preferences.stopAfterMinutes) 分钟",
                                "\(recorder.preferences.stopAfterMinutes) min"),
                            systemImage: "timer"
                        )
                        .fixedSize()
                        .help(localized("到时自动停止", "Stop automatically at the time limit"))
                    }
                } else {
                    Text(statusText).lineLimit(1)
                }
            }
            if let notice = recorder.microphoneNotice {
                Label(notice.title, systemImage: "mic.slash")
                    .foregroundStyle(.orange)
                    .lineLimit(1).help(notice.detail)
            } else if let estimate = recorder.recordingEstimate,
                recorder.space?.isLow != true, recorder.issue == nil
            {
                Text(estimate.label)
                    .lineLimit(1).layoutPriority(-1)
                    .help(
                        localized(
                            "按已录大小、可用空间与定时停止估算，预留导出空间。",
                            "Based on file growth, disk space and auto-stop, allowing room for export."
                        ))
            }
            Spacer(minLength: 4)
            if let space = recorder.space, space.isLow,
                recorder.canStop || recorder.canStart
                    || (canConfigure && recorder.lastRecording == nil)
            {
                Label(space.label, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).fixedSize()
                    .help(
                        localized("保存位置的可用空间不足 1 GB", "Less than 1 GB left on the recording volume")
                    )
            }
            if recorder.phase == .choosing || recorder.phase == .choosingRegion
                || recorder.phase == .countdown
            {
                Button(localized("取消", "Cancel")) { recorder.cancelPreparation() }.buttonStyle(
                    .plain)
            } else if recorder.canStop {
                if recorder.canPause {
                    Button(
                        recorder.phase == .paused
                            ? localized("继续", "Resume") : localized("暂停", "Pause")
                    ) {
                        Task { await recorder.togglePause() }
                    }
                    .buttonStyle(.plain).help(
                        localized(
                            "\(shortcuts.label(for: .pause)) 暂停／继续",
                            "\(shortcuts.label(for: .pause)) Pause or resume"))
                }
                Text(
                    ByteCountFormatter.string(
                        fromByteCount: Int64(recorder.fileBytes), countStyle: .file)
                )
                .monospacedDigit()
                .help(recorder.recordingEstimate?.label ?? localized("已录大小", "Recorded size"))
            } else if recorder.canRetryExport {
                Button(localized("重试保存", "Retry Save")) { Task { await recorder.retryExport() } }
                    .buttonStyle(.plain).foregroundStyle(RecorderAppearance.selectionColor)
            } else if let progress = recorder.exportProgress {
                ProgressView(value: progress).frame(width: 102).controlSize(.small)
            } else if let url = recorder.lastRecording, canConfigure && !recorder.canStart {
                RecordingActions(recorder: recorder, url: url)
            }
        }
        .font(.system(size: 10)).foregroundStyle(.secondary)
    }

    private var statusText: String {
        switch recorder.phase {
        case .choosing: return localized("选择要共享的屏幕或窗口…", "Choose a screen or window…")
        case .choosingRegion:
            return localized("选择屏幕后拖动框选 · Esc 取消", "Choose a display, then drag · Esc cancels")
        case .choosingDestination: return localized("选择保存文件夹…", "Choose a save folder…")
        case .countdown:
            return localized(
                "\(recorder.countdownRemaining) 秒后开始 · Esc 取消",
                "Starting in \(recorder.countdownRemaining)s · Esc cancels")
        case .requestingMicrophone: return localized("等待麦克风授权…", "Waiting for microphone access…")
        case .switchingMicrophone: return localized("正在切换麦克风…", "Switching microphone…")
        case .starting: return localized("正在启动…", "Starting…")
        case .recording: return recorder.durationSummary
        case .pausing: return localized("正在暂停…", "Pausing…")
        case .paused:
            return localized(
                "已暂停 · \(recorder.durationSummary)", "Paused · \(recorder.durationSummary)")
        case .finishing: return recorder.savingStatus
        case .stopFailed: return localized("停止失败，请重试", "Could not stop. Try again.")
        case .idle:
            return recorder.lastRecording != nil
                ? localized("录制已保存", "Saved")
                : localized("选择屏幕或窗口，开始录制", "Choose a screen or window to record")
        }
    }
}

private struct AudioLevelBar: View {
    let meter: RecordingAudioMeter

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let level = meter.level()
            Capsule()
                .fill(RecorderAppearance.selectionColor.opacity(0.16))
                .frame(width: 28, height: 3)
                .overlay(alignment: .leading) {
                    Capsule().fill(level > 0.97 ? Color.orange : RecorderAppearance.selectionColor)
                        .frame(width: 28 * level)
                }
                .accessibilityLabel(localized("音量", "Audio level"))
                .accessibilityValue("\(Int(level * 100))%")
        }
        .padding(.bottom, 1)
        .allowsHitTesting(false)
    }
}
