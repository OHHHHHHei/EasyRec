import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        RecordingShortcuts.shared.register()
        Task { await RecorderModel.shared.refreshSpace() }
        RecorderWindowController.shared.show()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @MainActor
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool)
        -> Bool
    {
        RecorderWindowController.shared.show()
        return false
    }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let recorder = RecorderModel.shared
        guard recorder.phase.isBusy else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = recorder.phase.title
        switch recorder.phase {
        case .countdown:
            alert.informativeText = localized(
                "请先取消倒计时再退出。", "Cancel the countdown before quitting.")
        case .finishing:
            alert.informativeText = localized(
                "请等待文件保存完成后再退出。", "Wait for the file to finish saving before quitting.")
        case .recording, .paused, .stopFailed:
            let action = recorder.recordAction.detail
            alert.informativeText = localized(
                "请在菜单栏中选择「\(action)」，保存完成后再退出。",
                "Choose “\(action)” in the menu bar and wait for the recording to save before quitting."
            )
        default:
            alert.informativeText = localized(
                "请等待当前操作完成后再退出。", "Wait for the current operation to finish before quitting.")
        }
        alert.runModal()
        return .terminateCancel
    }
}
