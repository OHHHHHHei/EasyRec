import SwiftUI

@MainActor
final class RecordingLibraryWindow: NSObject, NSWindowDelegate {
    static let shared = RecordingLibraryWindow()
    private var window: NSWindow?

    func show(_ recorder: RecorderModel) {
        if window == nil {
            let view = RecordingLibrary(recorder: recorder, history: recorder.recentRecordings)
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 448, height: 430),
                styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            panel.title = "EasyRec"
            panel.titlebarAppearsTransparent = true
            panel.appearance = NSAppearance(named: .aqua)
            panel.backgroundColor = .white
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.contentView = NSHostingView(rootView: view)
            panel.setContentSize(NSSize(width: 448, height: 430))
            panel.contentMinSize = NSSize(width: 408, height: 260)
            panel.delegate = self
            panel.center()
            window = panel
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) { window = nil }
}

extension View {
    func recordingDrag(_ url: URL) -> some View {
        onDrag {
            RecordingFile.dragItem(for: url)
        } preview: {
            Label(url.lastPathComponent, systemImage: "film")
                .lineLimit(1).padding(8).background(.regularMaterial, in: .rect(cornerRadius: 8))
        }
        .accessibilityLabel(localized("拖出视频文件即可分享", "Drag the video file to share"))
        .help(localized("拖出视频文件即可分享", "Drag the video file to share"))
    }
}

struct RecordingLibrary: View {
    @ObservedObject var recorder: RecorderModel
    @ObservedObject var history: RecentRecordings
    @ViewState private var query = ""
    @ViewState private var refresh = 0
    @ViewState private var clearing = false

    var body: some View {
        let entries = history.matching(query)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(localized("最近录制", "Recent Recordings")).font(.title3.weight(.semibold))
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(localized("搜索文件名", "Search filenames"), text: $query)
                        .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .accessibilityLabel(localized("清除搜索", "Clear search"))
                    }
                }
                .frame(maxWidth: 160).padding(.horizontal, 9).padding(.vertical, 6)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 8))
                Button {
                    refresh += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel(localized("刷新列表", "Refresh list"))
                .help(localized("刷新列表", "Refresh list"))
            }
            .buttonStyle(.plain).padding(.horizontal, 18).padding(.vertical, 12)
            Divider()
            if entries.isEmpty {
                ContentUnavailableView(
                    history.entries.isEmpty
                        ? localized("还没有录制", "No recordings yet")
                        : localized("没有匹配的录制", "No matching videos"),
                    systemImage: history.entries.isEmpty ? "film" : "magnifyingglass",
                    description: Text(
                        history.entries.isEmpty
                            ? localized(
                                "录制后，这里会显示最近的 10 个视频。", "Your last 10 recordings will appear here.")
                            : localized("试试其他文件名。", "Try another filename.")))
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(entries) { entry in
                            RecordingRow(recorder: recorder, entry: entry, refresh: refresh)
                            if entry.id != entries.last?.id { Divider().padding(.leading, 116) }
                        }
                    }
                    .padding(.horizontal, 10)
                }
            }
            if recorder.phase == .idle, let issue = recorder.issue {
                Text(issue).font(.caption).foregroundStyle(.orange)
                    .lineLimit(2).help(issue).padding(.horizontal, 18).padding(.vertical, 6)
            }
            Divider()
            HStack(spacing: 10) {
                Button {
                    recorder.openOutputDirectory()
                } label: {
                    Label(localized("打开保存目录", "Open Save Folder"), systemImage: "folder")
                }
                .foregroundStyle(RecorderAppearance.selectionColor)
                Spacer()
                if recorder.phase == .finishing {
                    Text(recorder.savingStatus).foregroundStyle(.secondary)
                } else {
                    Button(localized("清空记录", "Clear History")) { clearing = true }
                        .disabled(history.entries.isEmpty)
                        .alert(
                            localized("清空最近录制？", "Clear recording history?"),
                            isPresented: $clearing
                        ) {
                            Button(localized("取消", "Cancel"), role: .cancel) {}
                            Button(localized("清空记录", "Clear History")) { history.clear() }
                        } message: {
                            Text(localized("已保存的视频文件会保留。", "Your video files will be kept."))
                        }
                }
            }
            .buttonStyle(.plain).padding(.horizontal, 18).padding(.vertical, 13)
        }
        .font(.system(size: 12)).background(.white).preferredColorScheme(.light)
    }
}

private struct RecordingRow: View {
    @ObservedObject var recorder: RecorderModel
    let entry: RecentRecordings.Entry
    let refresh: Int
    @ViewState private var details: RecordingDetails?
    @ViewState private var preview = false
    @ViewState private var renaming = false
    @ViewState private var copied = false
    @ViewState private var hovered = false
    private var url: URL { entry.url }
    private var available: Bool { details?.bytes != nil }
    private var editable: Bool { recorder.phase == .idle }

    var body: some View {
        HStack(spacing: 12) {
            if available {
                thumbnail.recordingDrag(url)
            } else {
                thumbnail
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(url.lastPathComponent)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1).truncationMode(.middle).help(url.path)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                    .lineLimit(1).monospacedDigit()
            }
            Spacer(minLength: 0)
            if available {
                Button {
                    preview = true
                } label: {
                    Image(systemName: "play.circle").font(.system(size: 19))
                        .foregroundStyle(RecorderAppearance.selectionColor)
                }
                .buttonStyle(.plain).disabled(!editable)
                .help(localized("预览和裁剪", "Preview and trim"))
                .accessibilityLabel(localized("预览和裁剪", "Preview and trim"))
                .popover(isPresented: $preview) {
                    MoviePreview(url: url) { start, end in
                        preview = false
                        Task { await recorder.trimRecording(url, from: start, to: end) }
                    }
                }
            }
            Menu {
                if available {
                    Button(localized("预览和裁剪…", "Preview and Trim…")) { preview = true }
                        .disabled(!editable)
                    Button(localized("播放", "Play")) { recorder.playRecording(url) }
                    Button(localized("重命名…", "Rename…")) { renaming = true }.disabled(!editable)
                    Button(localized("复制视频文件", "Copy Video File")) {
                        copied = recorder.copyRecording(url)
                    }
                    Button(localized("在 Finder 中显示", "Show in Finder")) {
                        recorder.revealRecording(url)
                    }
                    Divider()
                }
                Button(localized("从列表移除并保留文件", "Remove from List and Keep File")) {
                    recorder.recentRecordings.remove(url)
                }
            } label: {
                Image(systemName: copied ? "checkmark" : "ellipsis")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 22, height: 24).contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(localized("更多操作", "More actions"))
            .popover(isPresented: $renaming) { RenameRecording(recorder: recorder, url: url) }
            .task(id: copied) {
                if copied {
                    try? await Task.sleep(for: .seconds(2))
                    copied = false
                }
            }
        }
        .padding(8)
        .background(hovered ? Color.blue.opacity(0.045) : Color.clear, in: .rect(cornerRadius: 10))
        .onHover { hovered = $0 }
        .onChange(of: recorder.phase) {
            if !editable {
                preview = false
                renaming = false
            }
        }
        .task(id: refresh) {
            let result = await RecordingDetails.load(url)
            if !Task.isCancelled { details = result }
        }
    }

    private var subtitle: String {
        guard let details else { return localized("读取中…", "Loading…") }
        guard let bytes = details.bytes else {
            return localized("文件不可用", "File unavailable")
        }
        let size = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        let time = RecentRecordings.Entry(url: url, duration: details.duration ?? entry.duration)
        return [time.timeLabel, details.resolution, size].compactMap { $0 }.joined(
            separator: "  ·  ")
    }

    private var thumbnail: some View {
        ZStack {
            Color.secondary.opacity(0.09)
            if let frame = details?.thumbnail {
                Image(decorative: frame, scale: 2).resizable().scaledToFill()
            } else {
                Image(systemName: details != nil && !available ? "questionmark.folder" : "film")
                    .font(.system(size: 20)).foregroundStyle(.tertiary)
            }
        }
        .frame(width: 96, height: 54).clipShape(.rect(cornerRadius: 7))
    }
}
