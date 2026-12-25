import AppKit
import SwiftUI

@main
struct EasyRecApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var recorder = RecorderModel.shared

    var body: some Scene {
        MenuBarExtra {
            Text(recorder.phase == .finishing ? recorder.savingStatus : recorder.phase.title)
            if recorder.phase == .countdown {
                Button(localized("取消倒计时", "Cancel Countdown")) { recorder.cancelCountdown() }
            }
            if recorder.canStop {
                Text(recorder.durationSummary)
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
            Button(localized("显示 EasyRec", "Show EasyRec")) {
                RecorderWindowController.shared.show()
            }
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
                let symbol = recorder.phase == .paused ? "⏸︎" : "●"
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
