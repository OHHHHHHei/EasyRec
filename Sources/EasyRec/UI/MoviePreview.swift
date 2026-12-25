import AVKit
import SwiftUI

struct MoviePreview: View {
    let url: URL
    let export: (Double, Double) -> Void
    @ViewState private var player: AVPlayer?
    @ViewState private var duration = 0.0
    @ViewState private var trimming = false
    @ViewState private var start = 0.0
    @ViewState private var end = 0.0
    @ViewState private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VideoPlayer(player: player)
                .frame(width: 384, height: 216)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            if trimming {
                trimControls
            } else {
                HStack {
                    Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button(localized("裁剪", "Trim")) {
                        player?.pause()
                        start = 0
                        end = duration
                        trimming = true
                    }.disabled(!duration.isFinite || duration <= 0.1)
                    Button(localized("播放", "Play")) { NSWorkspace.shared.open(url) }
                        .help(localized("在默认播放器中打开", "Open in the default player"))
                }
            }
            if let error { Text(error).foregroundStyle(.orange) }
        }
        .font(.system(size: 12)).foregroundStyle(.primary)
        .buttonStyle(.bordered).controlSize(.small)
        .frame(width: 384).padding(12).preferredColorScheme(.light).presentationBackground(.white)
        .task {
            let asset = AVURLAsset(url: url)
            player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
            do {
                duration = try await asset.load(.duration).seconds
            } catch {
                self.error = error.localizedDescription
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }

    private var trimControls: some View {
        VStack(spacing: 10) {
            HStack {
                endpoint(
                    label: localized("起点", "Start"), value: $start, limits: 0...max(0, end - 0.1))
                Spacer()
                endpoint(
                    label: localized("终点", "End"), value: $end,
                    limits: min(start + 0.1, duration)...duration)
            }
            TrimTimeline(duration: duration, start: $start, end: $end)
            HStack(spacing: 8) {
                Button {
                    player?.currentItem?.forwardPlaybackEndTime = time(end)
                    player?.seek(to: time(start), toleranceBefore: .zero, toleranceAfter: .zero)
                    player?.play()
                } label: {
                    Label(timestamp(end - start), systemImage: "play.fill")
                }
                .help(localized("播放选中片段", "Play selection"))
                Spacer()
                Button(localized("取消", "Cancel")) {
                    player?.pause()
                    player?.currentItem?.forwardPlaybackEndTime = .invalid
                    trimming = false
                }
                Button(localized("导出副本", "Export Copy")) { export(start, end) }
                    .buttonStyle(.borderedProminent)
                    .disabled(start == 0 && end == duration)
                    .help(localized("副本保存在原视频旁边", "Save a copy beside the original"))
            }
        }
        .monospacedDigit()
        .onChange(of: start) { seek(start) }
        .onChange(of: end) { seek(max(start, end - 1 / 60)) }
    }

    private func endpoint(label: String, value: Binding<Double>, limits: ClosedRange<Double>)
        -> some View
    {
        Stepper(value: value, in: limits, step: 0.1) {
            Text("\(label)  \(timestamp(value.wrappedValue))")
        }.fixedSize()
    }

    private func timestamp(_ seconds: Double) -> String {
        let tenths = Int((seconds * 10).rounded())
        let hours = tenths / 36000
        return (hours > 0 ? "\(hours):" : "")
            + String(format: "%02d:%02d.%d", tenths / 600 % 60, tenths / 10 % 60, tenths % 10)
    }

    private func time(_ seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: 600)
    }

    private func seek(_ seconds: Double) {
        player?.pause()
        player?.currentItem?.forwardPlaybackEndTime = .invalid
        player?.seek(to: time(seconds), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

private struct TrimTimeline: View {
    let duration: Double
    @Binding var start: Double
    @Binding var end: Double
    private enum Edge { case start, end }
    @ViewState private var dragging: Edge?

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width - 16)
            let left = 8 + width * start / duration
            let right = 8 + width * end / duration
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18)).frame(height: 8)
                Rectangle().fill(RecorderAppearance.selectionColor.opacity(0.55))
                    .frame(width: right - left, height: 8).offset(x: left)
                handle.offset(x: left - 8)
                handle.offset(x: right - 8)
            }
            .frame(height: 26)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { gesture in
                    let x = gesture.location.x
                    let time = min(1, max(0, (x - 8) / width)) * duration
                    if dragging == nil {
                        dragging = gesture.startLocation.x <= (left + right) / 2 ? .start : .end
                    }
                    if dragging == .start {
                        start = max(0, min(time, end - 0.1))
                    } else {
                        end = min(duration, max(time, start + 0.1))
                    }
                }.onEnded { _ in dragging = nil })
        }
        .frame(height: 26)
        .help(localized("拖动两端调整裁剪范围", "Drag either end to trim the video"))
    }

    private var handle: some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(RecorderAppearance.selectionColor)
            .frame(width: 16, height: 24)
            .overlay(Capsule().fill(.white).frame(width: 2, height: 12))
    }
}
