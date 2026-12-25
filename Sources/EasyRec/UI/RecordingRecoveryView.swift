import SwiftUI

struct RecordingRecoveryButton: View {
    @ObservedObject var recorder: RecorderModel
    @ViewState private var reviewing = false

    var body: some View {
        Button {
            reviewing = true
        } label: {
            Label(
                localized("有未完成的录制 · 查看", "Unfinished recording · Review"),
                systemImage: "arrow.counterclockwise.circle")
        }
        .buttonStyle(.plain).foregroundStyle(.orange)
        .popover(isPresented: $reviewing) {
            VStack(alignment: .leading, spacing: 12) {
                Text(localized("恢复未完成的录制", "Recover Recordings")).font(.headline)
                Text(
                    localized("将可读取的片段合并到当前保存位置。", "Save readable segments to your current folder.")
                )
                .fixedSize(horizontal: false, vertical: true)
                Text(recorder.outputDirectory.path)
                    .foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(recorder.recoveries) { item in
                            Divider()
                            Text(item.destination.lastPathComponent)
                                .lineLimit(1).truncationMode(.middle).help(item.directory.path)
                            HStack {
                                Button(localized("打开文件夹", "Open Folder")) {
                                    NSWorkspace.shared.open(item.directory)
                                }
                                Button(localized("移出列表", "Forget")) {
                                    recorder.forgetRecovery(item)
                                }.help(localized("保留磁盘上的文件", "Keep the files on disk"))
                                Spacer()
                                Button(localized("恢复", "Recover")) {
                                    reviewing = false
                                    Task { await recorder.recover(item) }
                                }.buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
                .frame(height: CGFloat(min(3, recorder.recoveries.count)) * 72)
                HStack {
                    Spacer()
                    Button(localized("稍后处理", "Later")) { reviewing = false }
                }
            }
            .controlSize(.small).buttonStyle(.bordered)
            .font(.system(size: 12)).foregroundStyle(.primary)
            .padding(16).frame(width: 326)
            .preferredColorScheme(.light).presentationBackground(.white)
        }
    }
}
