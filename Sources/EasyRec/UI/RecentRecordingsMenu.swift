import SwiftUI

struct RecentRecordingsMenu: View {
    let recorder: RecorderModel
    @ObservedObject var history: RecentRecordings

    var body: some View {
        Menu(localized("最近录制", "Recent Recordings")) {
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
            }
        }
        .disabled(history.entries.isEmpty)
    }

    private func title(for entry: RecentRecordings.Entry) -> String {
        let name = entry.url.lastPathComponent
        guard let duration = entry.duration else { return name }
        let seconds = Int(duration)
        let time =
            seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
        return "\(name)  ·  \(time)"
    }
}
