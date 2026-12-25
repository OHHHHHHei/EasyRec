import SwiftUI

struct RecordingActions: View {
    @ObservedObject var recorder: RecorderModel
    let url: URL
    @ViewState private var preview = false
    @ViewState private var renaming = false
    @ViewState private var copied = false

    var body: some View {
        HStack(spacing: 9) {
            Button(localized("播放", "Play")) { recorder.playRecording() }
            Button(localized("预览", "Preview")) { preview = true }
                .popover(isPresented: $preview) {
                    MoviePreview(url: url) { start, end in
                        preview = false
                        Task { await recorder.trimRecording(url, from: start, to: end) }
                    }
                }
            Button(copied ? localized("已复制", "Copied") : localized("复制", "Copy")) {
                copied = recorder.copyRecording()
            }
            .help(localized("复制视频文件", "Copy Video File"))
            .task(id: copied) {
                if copied {
                    try? await Task.sleep(for: .seconds(2))
                    copied = false
                }
            }
            Button(localized("重命名", "Rename")) { renaming = true }
                .popover(isPresented: $renaming) {
                    RenameRecording(
                        recorder: recorder, name: url.deletingPathExtension().lastPathComponent)
                }
            Button(localized("文件", "Finder")) { recorder.revealRecording() }
                .help(localized("在 Finder 中显示", "Show in Finder"))
        }
        .buttonStyle(.plain)
        .foregroundStyle(RecorderAppearance.selectionColor)
        .fixedSize()
    }
}

private struct RenameRecording: View {
    @ObservedObject var recorder: RecorderModel
    @ViewState var name: String
    @Environment(\.dismiss) private var dismiss
    @ViewState private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized("重命名视频", "Rename Video")).font(.headline)
            HStack {
                TextField(localized("文件名", "File name"), text: $name).onSubmit(save)
                Text(".mp4").foregroundStyle(.secondary)
            }
            if let error { Text(error).foregroundStyle(.orange).font(.caption) }
            HStack {
                Spacer()
                Button(localized("取消", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(localized("保存", "Save"), action: save).buttonStyle(.borderedProminent)
            }
        }
        .padding(16).frame(width: 300).presentationBackground(.white)
    }

    private func save() {
        do {
            try recorder.renameRecording(to: name)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
