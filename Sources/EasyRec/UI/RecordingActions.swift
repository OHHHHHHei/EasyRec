import AVKit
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
                .popover(isPresented: $preview) { MoviePreview(url: url) }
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

private struct MoviePreview: View {
    let url: URL
    @ViewState private var player: AVPlayer?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VideoPlayer(player: player)
                .frame(width: 384, height: 216)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            HStack {
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button(localized("播放", "Play")) { NSWorkspace.shared.open(url) }
                    .help(localized("在默认播放器中打开", "Open in the default player")).controlSize(.small)
            }
        }
        .frame(width: 384).padding(12).presentationBackground(.white)
        .onAppear { player = AVPlayer(url: url) }
        .onDisappear {
            player?.pause()
            player = nil
        }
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
