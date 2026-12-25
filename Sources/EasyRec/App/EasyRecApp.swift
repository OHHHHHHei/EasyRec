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
                Button("取消倒计时") { recorder.cancelCountdown() }
            }
            if recorder.canStop {
                Text(recorder.formattedDuration)
                Button(recorder.phase == .stopFailed ? "重试停止" : "停止并保存") {
                    Task { await recorder.stop() }
                }
            }
            if recorder.canPause {
                Button(recorder.phase == .paused ? "继续录制" : "暂停录制") {
                    Task { await recorder.togglePause() }
                }
                if recorder.preferences.microphone {
                    Button(recorder.isMicrophoneMuted ? "恢复麦克风" : "静音麦克风") {
                        Task { await recorder.toggleMicrophoneMute() }
                    }
                    .disabled(!recorder.canToggleMicrophone)
                }
            }
            Divider()
            if recorder.canRetryExport {
                Button("重试保存") { Task { await recorder.retryExport() } }
            }
            if recorder.recoveryDirectory != nil {
                Button("打开保留的录制片段") { recorder.revealRecovery() }
            }
            Button("显示 EasyRec") { RecorderWindowController.shared.show() }
            if recorder.lastRecording != nil {
                Button("复制视频文件") { recorder.copyRecording() }
                Button("播放上次录制") { recorder.playRecording() }
                Button("在 Finder 中显示上次录制") { recorder.revealRecording() }
            }
            Divider()
            Button("退出") { NSApp.terminate(nil) }
        } label: {
            switch recorder.phase {
            case .recording, .paused, .switchingMicrophone:
                let duration = recorder.formattedDuration
                let time = duration.hasPrefix("00:") ? String(duration.dropFirst(3)) : duration
                let symbol = recorder.phase == .paused ? "⏸︎" : "●"
                Text(verbatim: "\(symbol) \(time)")
                    .monospacedDigit()
                    .accessibilityLabel("EasyRec，\(recorder.phase.title)，\(duration)")
            case .countdown:
                Text("\(recorder.countdownRemaining) 秒后录制").monospacedDigit()
            case .requestingMicrophone, .starting, .pausing, .finishing, .stopFailed:
                Text(recorder.phase == .finishing ? recorder.savingStatus : recorder.phase.title)
            case .idle, .choosing, .choosingDestination, .choosingRegion:
                Image(systemName: "record.circle").accessibilityLabel("EasyRec")
            }
        }
    }
}
