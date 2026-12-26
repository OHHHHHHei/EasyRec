import SwiftUI

extension View {
    func recordingPreview(_ url: URL, recorder: RecorderModel, isPresented: Binding<Bool>)
        -> some View
    {
        popover(isPresented: isPresented) {
            MoviePreview(url: url) { start, end in
                isPresented.wrappedValue = false
                Task { await recorder.trimRecording(url, from: start, to: end) }
            }
        }
    }

    func copyFeedback(_ copied: Binding<Bool>) -> some View {
        task(id: copied.wrappedValue) {
            guard copied.wrappedValue else { return }
            try? await Task.sleep(for: .seconds(2))
            copied.wrappedValue = false
        }
    }
}

struct RecordingActions: View {
    @ObservedObject var recorder: RecorderModel
    let url: URL
    @ViewState private var preview = false
    @ViewState private var renaming = false
    @ViewState private var copied = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "film")
                .frame(width: 17, height: 14).contentShape(Rectangle())
                .recordingDrag(url)
            Button(localized("播放", "Play")) { recorder.playRecording(url) }
            Button(localized("预览", "Preview")) { preview = true }
                .recordingPreview(url, recorder: recorder, isPresented: $preview)
            Button(copied ? localized("已复制", "Copied") : localized("复制", "Copy")) {
                copied = recorder.copyRecording(url)
            }
            .help(localized("复制视频文件", "Copy Video File"))
            .copyFeedback($copied)
            Button(localized("重命名", "Rename")) { renaming = true }
                .popover(isPresented: $renaming) {
                    RenameRecording(recorder: recorder, url: url)
                }
            Button(localized("文件", "Finder")) { recorder.revealRecording(url) }
                .help(localized("在 Finder 中显示", "Show in Finder"))
            Button {
                RecordingLibraryWindow.shared.show(recorder)
            } label: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .accessibilityLabel(localized("最近录制", "Recent Recordings"))
            .help(localized("管理最近录制", "Manage recent recordings"))
        }
        .buttonStyle(.plain)
        .foregroundStyle(RecorderAppearance.selectionColor)
        .fixedSize()
    }
}

struct RenameRecording: View {
    @ObservedObject var recorder: RecorderModel
    let url: URL
    @ViewState private var name: String
    @Environment(\.dismiss) private var dismiss
    @ViewState private var error: String?

    init(recorder: RecorderModel, url: URL) {
        self.recorder = recorder
        self.url = url
        _name = ViewState(initialValue: url.deletingPathExtension().lastPathComponent)
    }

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
            try recorder.renameRecording(url, to: name)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
