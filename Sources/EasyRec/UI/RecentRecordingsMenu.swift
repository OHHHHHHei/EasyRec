import SwiftUI

struct RecentRecordingsMenu: View {
    let recorder: RecorderModel
    @ObservedObject var history: RecentRecordings

    var body: some View {
        Menu(localized("最近录制", "Recent Recordings")) {
            Button(localized("管理录制…", "Manage Recordings…")) {
                RecordingLibraryWindow.shared.show(recorder)
            }
            Divider()
            ForEach(history.entries) { entry in
                let url = entry.url
                Menu(title(for: entry)) {
                    Text(url.deletingLastPathComponent().path)
                    Divider()
                    if FileManager.default.fileExists(atPath: url.path) {
                        Button(localized("播放", "Play")) { recorder.playRecording(url) }
                        Button(localized("复制视频文件", "Copy Video File")) {
                            recorder.copyRecording(url)
                        }
                        Button(localized("在 Finder 中显示", "Show in Finder")) {
                            recorder.revealRecording(url)
                        }
                    } else {
                        Text(localized("文件不可用", "File unavailable"))
                    }
                    Divider()
                    Button(localized("从列表移除", "Remove from List")) { history.remove(url) }
                }
            }
            Divider()
            Button(localized("清空记录（保留文件）", "Clear History (Keep Files)")) {
                history.clear()
            }.disabled(history.entries.isEmpty)
        }
    }

    private func title(for entry: RecentRecordings.Entry) -> String {
        let name = entry.url.lastPathComponent
        guard let time = entry.timeLabel else { return name }
        return "\(name)  ·  \(time)"
    }
}
