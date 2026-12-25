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
            Button("播放") { recorder.playRecording() }
            Button("预览") { preview = true }
                .popover(isPresented: $preview) { MoviePreview(url: url) }
            Button(copied ? "已复制" : "复制") {
                copied = recorder.copyRecording()
            }
            .help("复制视频文件")
            .task(id: copied) {
                if copied {
                    try? await Task.sleep(for: .seconds(2))
                    copied = false
                }
            }
            Button("重命名") { renaming = true }
                .popover(isPresented: $renaming) {
                    RenameRecording(
                        recorder: recorder, name: url.deletingPathExtension().lastPathComponent)
                }
            Button("文件") { recorder.revealRecording() }
                .help("在 Finder 中显示")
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
                Button("播放") { NSWorkspace.shared.open(url) }
                    .help("在默认播放器中打开").controlSize(.small)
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
            Text("重命名视频").font(.headline)
            HStack {
                TextField("文件名", text: $name).onSubmit(save)
                Text(".mp4").foregroundStyle(.secondary)
            }
            if let error { Text(error).foregroundStyle(.orange).font(.caption) }
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存", action: save).buttonStyle(.borderedProminent)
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
