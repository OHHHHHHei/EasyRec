import AVFoundation

/// Each pause closes a real MP4. Only a successful final save removes these files.
@MainActor
final class RecordingSegments {
    let destination: URL
    let directory: URL
    private(set) var files: [URL] = []
    private(set) var bytes = 0
    var skippedParts = 0
    private let frameDuration: CMTime

    init(destination: URL, framesPerSecond: Int = 30) throws {
        frameDuration = CMTime(value: 1, timescale: Int32(framesPerSecond))
        self.destination = destination
        directory = destination.deletingPathExtension().appendingPathExtension("segments")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    }

    init(reopening item: PendingRecording) {
        destination = item.destination
        directory = item.directory
        frameDuration = CMTime(value: 1, timescale: Int32(item.framesPerSecond))
    }

    var nextURL: URL { directory.appendingPathComponent("part-\(files.count + 1).mp4") }

    func append(_ url: URL, bytes: Int) {
        files.append(url)
        self.bytes += bytes
    }

    static func availableDestination(_ proposed: URL, reservingSegments: Bool = false) -> URL {
        let base = proposed.deletingPathExtension()
        var candidate = proposed
        var suffix = 2
        func occupied(_ url: URL) -> Bool {
            if FileManager.default.fileExists(atPath: url.path) { return true }
            let directory = url.deletingPathExtension().appendingPathExtension("segments")
            return reservingSegments && FileManager.default.fileExists(atPath: directory.path)
        }
        while occupied(candidate) {
            candidate = base.deletingLastPathComponent()
                .appendingPathComponent("\(base.lastPathComponent)-\(suffix).mp4")
            suffix += 1
        }
        return candidate
    }

    func save(
        to newDestination: URL? = nil, progress: @escaping (Double) -> Void = { _ in }
    ) async throws -> URL {
        guard !files.isEmpty else { throw SegmentError.noVideo }
        let destination = newDestination ?? self.destination
        if files.count == 1 {
            let asset = AVURLAsset(url: files[0])
            guard let video = try await asset.loadTracks(withMediaType: .video).first else {
                throw SegmentError.noVideo
            }
            let range = try await video.load(.timeRange)
            if Self.staticTail(in: video, range: range, frame: frameDuration) != nil {
                // Remux the edit duration into the samples without re-encoding the recording.
                guard let exporter = AVAssetExportSession(
                    asset: asset, presetName: AVAssetExportPresetPassthrough)
                else { throw SegmentError.exportUnavailable }
                try await Self.export(exporter, to: destination, progress: progress)
                try? FileManager.default.removeItem(at: files[0])
            } else {
                try FileManager.default.moveItem(at: files[0], to: destination)
            }
        } else {
            try await Self.concatenate(
                files, to: destination, frameDuration: frameDuration, progress: progress)
            for file in files { try? FileManager.default.removeItem(at: file) }
        }
        // A retry can save into the recovery folder itself. Only remove it if empty.
        _ = rmdir(directory.path)
        return destination
    }

    // ScreenCaptureKit can hold the last frame using only the MP4 edit list.
    // Compare the encoded span with the track duration, allowing one frame of rounding.
    private static func staticTail(
        in track: AVAssetTrack, range: CMTimeRange, frame: CMTime
    ) -> CMTimeRange? {
        guard let first = track.makeSampleCursorAtFirstSampleInDecodeOrder(),
            let last = track.makeSampleCursorAtLastSampleInDecodeOrder()
        else { return nil }
        let encoded = last.decodeTimeStamp - first.decodeTimeStamp + last.currentSampleDuration
        guard range.duration - encoded > frame else { return nil }

        // H.264 can decode frames out of presentation order. Use the last visible frame.
        last.stepInPresentationOrder(byCount: Int64.max)
        let start = range.start + (last.presentationTimeStamp - first.presentationTimeStamp)
        return CMTimeRange(start: start, duration: frame)
    }

    static func concatenate(
        _ files: [URL], to destination: URL,
        frameDuration: CMTime = CMTime(value: 1, timescale: 30),
        progress: @escaping (Double) -> Void = { _ in }
    ) async throws {
        progress(0)
        let composition = AVMutableComposition()
        guard
            let video = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw SegmentError.noVideo }
        var audioTracks: [AVMutableCompositionTrack] = []
        var cursor = CMTime.zero
        var holdsLastFrame = false
        for (index, file) in files.enumerated() {
            let asset = AVURLAsset(url: file)
            guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first else {
                throw SegmentError.noVideo
            }
            let range = try await sourceVideo.load(.timeRange)
            guard range.duration.isNumeric, range.duration > .zero else {
                throw SegmentError.noVideo
            }
            if cursor == .zero {
                video.preferredTransform = try await sourceVideo.load(.preferredTransform)
            }
            try video.insertTimeRange(range, of: sourceVideo, at: cursor)
            // The next segment pins each interior boundary. Pin the final boundary too,
            // otherwise the video compositor can stop at the last changed frame.
            if index == files.count - 1,
                let frame = staticTail(in: sourceVideo, range: range, frame: frameDuration)
            {
                holdsLastFrame = true
                let at = cursor + range.duration - frame.duration
                video.removeTimeRange(CMTimeRange(start: at, duration: frame.duration))
                try video.insertTimeRange(frame, of: sourceVideo, at: at)
            }
            for (index, sourceAudio) in try await asset.loadTracks(withMediaType: .audio)
                .enumerated()
            {
                if index == audioTracks.count {
                    guard
                        let track = composition.addMutableTrack(
                            withMediaType: .audio,
                            preferredTrackID: kCMPersistentTrackID_Invalid)
                    else { throw SegmentError.exportUnavailable }
                    audioTracks.append(track)
                }
                let audioRange = try await sourceAudio.load(.timeRange).intersection(range)
                if !audioRange.isEmpty {
                    // Keep the original audio offset; empty leading/trailing time stays silent.
                    try audioTracks[index].insertTimeRange(
                        audioRange, of: sourceAudio,
                        at: cursor + audioRange.start - range.start)
                }
            }
            cursor = cursor + range.duration
        }
        guard
            let exporter = AVAssetExportSession(
                asset: composition, presetName: AVAssetExportPresetHighestQuality)
        else {
            throw SegmentError.exportUnavailable
        }
        // Render a silent interval into the single audio track. Some decoders
        // repeat the previous audio when a gap is represented only by MP4 edits.
        if audioTracks.count == 1 && audioTracks[0].segments.contains(where: { $0.isEmpty }) {
            let mix = AVMutableAudioMix()
            let parameters = AVMutableAudioMixInputParameters(track: audioTracks[0])
            parameters.setVolume(1, at: .zero)
            mix.inputParameters = [parameters]
            exporter.audioMix = mix
        }
        // Re-encode joins to avoid compressed samples leaking across pause boundaries.
        // With a static tail, source timestamps can stop before the last composition edit.
        if holdsLastFrame {
            exporter.videoComposition = try await timedComposition(composition, frameDuration)
            exporter.timeRange = CMTimeRange(start: .zero, duration: cursor)
        } else {
            exporter.videoComposition = try await AVVideoComposition.videoComposition(
                withPropertiesOf: composition)
        }
        try await export(exporter, to: destination, progress: progress)
    }

    static func trim(
        _ source: URL, from start: Double, to end: Double,
        progress: @escaping (Double) -> Void = { _ in }
    ) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration)
        guard start >= 0, end > start, end <= duration.seconds else {
            throw SegmentError.invalidRange
        }
        let file = source.deletingPathExtension().lastPathComponent + "-trim.mp4"
        let destination = availableDestination(
            source.deletingLastPathComponent().appendingPathComponent(file))
        guard
            let exporter = AVAssetExportSession(
                asset: asset, presetName: AVAssetExportPresetHighestQuality)
        else { throw SegmentError.exportUnavailable }
        // Re-encode to cut between keyframes. Passthrough can leave discarded footage in the file.
        exporter.videoComposition = try await AVVideoComposition.videoComposition(
            withPropertiesOf: asset)
        exporter.timeRange = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 600),
            end: CMTime(seconds: end, preferredTimescale: 600))
        progress(0)
        try await export(exporter, to: destination, progress: progress)
        return destination
    }

    private static func timedComposition(_ asset: AVAsset, _ frame: CMTime) async throws
        -> AVVideoComposition
    {
        if #available(macOS 26.0, *) {
            var config = try await AVVideoComposition.Configuration(for: asset)
            config.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
            config.frameDuration = frame
            return AVVideoComposition(configuration: config)
        } else {
            let video = try await AVMutableVideoComposition.videoComposition(withPropertiesOf: asset)
            video.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
            video.frameDuration = frame
            return video
        }
    }

    private static func export(
        _ exporter: AVAssetExportSession, to destination: URL, progress: @escaping (Double) -> Void
    ) async throws {
        let monitor = Task { @MainActor in
            for await state in exporter.states(updateInterval: 0.25) {
                guard !Task.isCancelled else { return }
                if case .exporting(let value) = state { progress(value.fractionCompleted) }
            }
        }
        defer { monitor.cancel() }
        try await exporter.export(to: destination, as: .mp4)
        progress(1)
    }
}

private enum SegmentError: LocalizedError {
    case noVideo, exportUnavailable, invalidRange
    var errorDescription: String? {
        switch self {
        case .invalidRange: return localized("请选择有效的裁剪范围。", "Choose a valid trim range.")
        case .noVideo: return localized("录制片段没有可用的视频画面。", "No usable video in this segment.")
        case .exportUnavailable:
            return localized("无法创建 MP4 导出任务。", "Could not create the MP4 export session.")
        }
    }
}
