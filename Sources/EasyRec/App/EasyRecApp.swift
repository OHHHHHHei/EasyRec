import AppKit
import SwiftUI

@main
struct EasyRecApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var recorder = RecorderModel.shared

    var body: some Scene {
        MenuBarExtra {
            Text(recorder.phase == .finishing ? recorder.savingStatus : recorder.phase.title)
            if let space = recorder.space, space.isLow {
                Label(
                    localized("磁盘空间不足 · ", "Low disk space · ") + space.label,
                    systemImage: "exclamationmark.triangle.fill")
            }
            if let notice = recorder.microphoneNotice {
                Label(notice.detail, systemImage: "mic.slash")
            }
            if recorder.phase == .countdown {
                Button(localized("取消倒计时", "Cancel Countdown")) { recorder.cancelCountdown() }
            }
            if recorder.canStop {
                Text(recorder.durationSummary)
                if let estimate = recorder.recordingEstimate {
                    Label(estimate.label, systemImage: "hourglass")
                }
                Button(
                    recorder.phase == .stopFailed
                        ? localized("重试停止", "Retry Stop") : localized("停止并保存", "Stop and Save")
                ) {
                    Task { await recorder.stop() }
                }
            }
            if recorder.canPause {
                Button(
                    recorder.phase == .paused
                        ? localized("继续录制", "Resume Recording")
                        : localized("暂停录制", "Pause Recording")
                ) {
                    Task { await recorder.togglePause() }
                }
                if recorder.preferences.microphone {
                    Button(
                        recorder.isMicrophoneMuted
                            ? localized("恢复麦克风", "Unmute Microphone")
                            : localized("静音麦克风", "Mute Microphone")
                    ) {
                        Task { await recorder.toggleMicrophoneMute() }
                    }
                    .disabled(!recorder.canToggleMicrophone)
                }
            }
            Divider()
            if recorder.canRetryExport {
                Button(localized("重试保存", "Retry Save")) { Task { await recorder.retryExport() } }
            }
            if recorder.recoveryDirectory != nil {
                Button(localized("打开保留的录制片段", "Open Saved Segments")) { recorder.revealRecovery() }
            }
            if recorder.phase == .idle && !recorder.recoveries.isEmpty {
                Menu(localized("未完成的录制", "Unfinished Recordings")) {
                    ForEach(recorder.recoveries) { item in
                        Menu(item.destination.lastPathComponent) {
                            Button(localized("恢复到当前保存位置", "Recover to Current Folder")) {
                                Task { await recorder.recover(item) }
                            }
                            Button(localized("打开录制片段", "Open Segments")) {
                                NSWorkspace.shared.open(item.directory)
                            }
                            Button(localized("移出列表并保留文件", "Forget and Keep Files")) {
                                recorder.forgetRecovery(item)
                            }
                        }
                    }
                }
            }
            Button(localized("显示 EasyRec", "Show EasyRec")) {
                RecorderWindowController.shared.show()
            }
            if recorder.phase == .idle {
                Menu(localized("录制预设", "Recording Presets")) {
                    PresetChoices(recorder: recorder, menuBar: true)
                }
            }
            if recorder.canRecordAgain {
                Button(recorder.recordAgainTitle) {
                    Task { await recorder.recordAgain() }
                }
            }
            RecentRecordingsMenu(recorder: recorder, history: recorder.recentRecordings)
            if recorder.lastRecording != nil {
                Button(localized("复制视频文件", "Copy Video File")) { recorder.copyRecording() }
                Button(localized("播放上次录制", "Play Last Recording")) { recorder.playRecording() }
                Button(localized("在 Finder 中显示上次录制", "Show Last Recording in Finder")) {
                    recorder.revealRecording()
                }
            }
            Divider()
            Button(localized("退出", "Quit")) { NSApp.terminate(nil) }
        } label: {
            switch recorder.phase {
            case .recording, .paused, .switchingMicrophone:
                let duration = recorder.formattedDuration
                let time = duration.hasPrefix("00:") ? String(duration.dropFirst(3)) : duration
                let warning = recorder.microphoneNotice != nil || recorder.space?.isLow == true
                let symbol = warning ? "⚠︎" : (recorder.phase == .paused ? "⏸︎" : "●")
                Text(verbatim: "\(symbol) \(time)")
                    .monospacedDigit()
                    .accessibilityLabel("EasyRec · \(recorder.phase.title) · \(duration)")
            case .countdown:
                Text(
                    localized(
                        "\(recorder.countdownRemaining) 秒后录制",
                        "Recording in \(recorder.countdownRemaining)s")
                ).monospacedDigit()
            case .requestingMicrophone, .starting, .pausing, .finishing, .stopFailed:
                Text(recorder.phase == .finishing ? recorder.savingStatus : recorder.phase.title)
            case .idle, .choosing, .choosingDestination, .choosingRegion:
                Image(systemName: "record.circle").accessibilityLabel("EasyRec")
            }
        }
    }
}
