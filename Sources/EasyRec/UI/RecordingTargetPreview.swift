import ScreenCaptureKit
import SwiftUI

struct RecordingTargetSummary: View {
    @ObservedObject var recorder: RecorderModel
    @ViewState private var showsPreview = false

    var body: some View {
        HStack(spacing: 6) {
            Text(recorder.targetName)
                .lineLimit(1).truncationMode(.middle).help(recorder.targetName)
            if let size = recorder.targetPixelSize {
                Text(verbatim: "\(size.width) × \(size.height)").monospacedDigit().fixedSize()
            }
            Button {
                showsPreview = true
            } label: {
                Label(localized("预览", "Preview"), systemImage: "eye")
                    .foregroundStyle(RecorderAppearance.selectionColor)
            }
            .fixedSize().buttonStyle(.plain)
            .popover(isPresented: $showsPreview) {
                if let filter = recorder.filter, let size = recorder.targetPixelSize {
                    RecordingTargetPreview(
                        name: recorder.targetName, filter: filter, region: recorder.region,
                        size: size, showsCursor: recorder.preferences.showsCursor)
                }
            }
        }
    }
}

/// Take one frame only on request, using the same picker grant and crop as the recording.
private struct RecordingTargetPreview: View {
    let name: String
    let filter: SCContentFilter
    let region: CGRect?
    let size: CaptureGeometry
    let showsCursor: Bool
    @ViewState private var image: CGImage?
    @ViewState private var failure: String?
    @ViewState private var refresh = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(name).font(.headline).lineLimit(2).truncationMode(.middle)
                Spacer()
                Button {
                    refresh += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain).accessibilityLabel(localized("刷新预览", "Refresh preview"))
                .disabled(image == nil && failure == nil)
            }
            Group {
                if let image {
                    Image(image, scale: 1, label: Text(localized("录制内容预览", "Recording preview")))
                        .resizable().scaledToFit()
                } else if let failure {
                    Text(failure)
                        .font(.callout).foregroundStyle(.secondary).padding()
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: 300, height: 168)
            .background(.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(
                verbatim: localized(
                    "输出 \(size.width) × \(size.height) 像素 · 单帧预览",
                    "Output \(size.width) × \(size.height) px · Still preview")
            )
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14).frame(width: 328).preferredColorScheme(.light)
        .presentationBackground(.white)
        .task(id: refresh) {
            failure = nil
            image = nil
            do {
                let frame = try await PreviewFrame().capture(
                    filter: filter, size: size, region: region, showsCursor: showsCursor)
                if !Task.isCancelled { image = frame }
            } catch {
                if !Task.isCancelled {
                    failure = localized(
                        "无法预览，请刷新或重新选择录制目标。\n\(error.localizedDescription)",
                        "Refresh the preview or select the source again.\n\(error.localizedDescription)"
                    )
                }
            }
        }
    }
}
