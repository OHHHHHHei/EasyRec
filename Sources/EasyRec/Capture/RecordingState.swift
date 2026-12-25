import Foundation

enum CaptureTargetKind {
    case display, window, region
}

enum RecordingPhase {
    case idle, choosing, choosingDestination, choosingRegion, requestingMicrophone, countdown,
        starting, recording, switchingMicrophone, pausing, paused, finishing, stopFailed

    var isBusy: Bool {
        switch self {
        case .idle, .choosing, .choosingDestination, .choosingRegion: return false
        case .requestingMicrophone, .countdown, .starting, .recording, .switchingMicrophone,
            .pausing, .paused, .finishing, .stopFailed:
            return true
        }
    }
    var title: String {
        switch self {
        case .idle: return localized("准备录制", "Ready")
        case .choosing: return localized("选择录制内容", "Choosing source")
        case .choosingDestination: return localized("选择保存位置", "Choosing folder")
        case .choosingRegion: return localized("框选录制区域", "Select Region")
        case .requestingMicrophone: return localized("等待麦克风授权", "Waiting for mic access")
        case .countdown: return localized("即将开始录制", "Starting soon")
        case .starting: return localized("正在启动", "Starting")
        case .recording: return localized("正在录制", "Recording")
        case .switchingMicrophone: return localized("正在切换麦克风", "Switching mic")
        case .pausing: return localized("正在暂停", "Pausing")
        case .paused: return localized("已暂停", "Paused")
        case .finishing: return localized("正在保存", "Saving")
        case .stopFailed: return localized("请重试停止", "Retry Stop")
        }
    }
}

enum CaptureError: LocalizedError {
    case invalidSize
    case microphoneUnavailable
    case microphoneDenied

    var errorDescription: String? {
        switch self {
        case .invalidSize:
            return localized(
                "录制区域尺寸无效，请重新选择屏幕或窗口。", "Invalid dimensions. Choose the screen or window again.")
        case .microphoneUnavailable:
            return localized(
                "所选麦克风不可用，请在设置中重新选择。", "Microphone unavailable. Choose another input in Settings.")
        case .microphoneDenied:
            return localized(
                "麦克风权限未开启。请在系统设置中允许访问，或关闭麦克风录制。",
                "Allow microphone access in System Settings or turn off the microphone.")
        }
    }
}
