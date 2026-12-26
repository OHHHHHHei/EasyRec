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
        let saved = try await saveWithoutReencoding(to: destination, progress: progress)
        if !saved {
            try await Self.concatenate(
                files, to: destination, frameDuration: frameDuration, progress: progress)
            for file in files { try? FileManager.default.removeItem(at: file) }
        }
        // A retry can save into the recovery folder itself. Only remove it if empty.
        _ = rmdir(directory.path)
        return destination
    }

    private func saveWithoutReencoding(to destination: URL, progress: @escaping (Double) -> Void)
        async throws -> Bool
    {
        guard files.count == 1 else { return false }
        let file = files[0]
        let asset = AVURLAsset(url: file)
        guard let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw SegmentError.noVideo
        }
        let range = try await video.load(.timeRange)
        // The compositor can hold the final picture when audio continues beyond it.
        for audio in try await asset.loadTracks(withMediaType: .audio) {
            let end = try await audio.load(.timeRange).end
            if end - range.end > frameDuration { return false }
        }
        if Self.staticTail(in: video, range: range, frame: frameDuration) != nil {
            // Remux the edit duration into the samples without re-encoding the recording.
            guard
                let exporter = AVAssetExportSession(
                    asset: asset, presetName: AVAssetExportPresetPassthrough)
            else { throw SegmentError.exportUnavailable }
            try await Self.export(exporter, to: destination, progress: progress)
            try? FileManager.default.removeItem(at: file)
        } else {
            try FileManager.default.moveItem(at: file, to: destination)
        }
        return true
    }

    // ScreenCaptureKit can hold the last frame using only the MP4 edit list.
    // Compare the encoded span with the track duration, allowing one frame of rounding.
    private static func staticTail(
        in track: AVAssetTrack, range: CMTimeRange, frame: CMTime, fixedFrameRate: Bool = false
    ) -> CMTimeRange? {
        guard let first = track.makeSampleCursorAtFirstSampleInDecodeOrder(),
            let last = track.makeSampleCursorAtLastSampleInDecodeOrder()
        else { return nil }
        let encoded = last.decodeTimeStamp - first.decodeTimeStamp + last.currentSampleDuration
        // A fixed-rate compositor stops at the last presentation timestamp, even
        // when that sample has a long duration. Pin its picture at the end too.
        guard fixedFrameRate || range.duration - encoded > frame else { return nil }

        // H.264 can decode frames out of presentation order. Use the last visible frame.
        last.stepInPresentationOrder(byCount: Int64.max)
        let start = range.start + (last.presentationTimeStamp - first.presentationTimeStamp)
        guard range.end - start > frame else { return nil }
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
        var parts: [AudioJoin.Part] = []
        var cursor = CMTime.zero
        var holdsLastFrame = false
        for (part, file) in files.enumerated() {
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
            // A static screen can stop delivering frames before the microphone stops.
            // Keep the final picture over that audio, allowing a frame for rounding.
            var tracks: [AudioJoin.Source] = []
            var end = range.end
            for track in try await asset.loadTracks(withMediaType: .audio) {
                let audio = try await track.load(.timeRange)
                tracks.append(AudioJoin.Source(track: track, range: audio))
                end = max(end, audio.end)
            }
            let extend = end - range.end > frameDuration
            let timeline = extend ? CMTimeRange(start: range.start, end: end) : range
            try video.insertTimeRange(timeline, of: sourceVideo, at: cursor)
            if part == files.count - 1 || extend,
                let frame = staticTail(
                    in: sourceVideo, range: timeline, frame: frameDuration,
                    fixedFrameRate: holdsLastFrame || extend)
            {
                holdsLastFrame = true
                let at = cursor + timeline.duration - frame.duration
                video.removeTimeRange(CMTimeRange(start: at, duration: frame.duration))
                try video.insertTimeRange(frame, of: sourceVideo, at: at)
            }
            parts.append(
                AudioJoin.Part(asset: asset, tracks: tracks, video: timeline, start: cursor))
            cursor = cursor + timeline.duration
        }

        var temporaryAudio: [URL] = []
        defer { for url in temporaryAudio { try? FileManager.default.removeItem(at: url) } }
        let trackCount = parts.map { $0.tracks.count }.max() ?? 0
        let audioShare = trackCount == 0 ? 0.0 : 0.15
        for index in 0..<trackCount {
            let url = destination.deletingLastPathComponent()
                .appendingPathComponent(".EasyRec-\(UUID().uuidString).m4a")
            temporaryAudio.append(url)
            try await AudioJoin.render(parts, track: index, to: url) { fraction in
                progress(audioShare * (Double(index) + fraction) / Double(trackCount))
            }
            let audio = AVURLAsset(url: url)
            guard let source = try await audio.loadTracks(withMediaType: .audio).first,
                let track = composition.addMutableTrack(
                    withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw SegmentError.exportUnavailable }
            let range = try await source.load(.timeRange)
            try track.insertTimeRange(range, of: source, at: .zero)
        }
        guard
            let exporter = AVAssetExportSession(
                asset: composition, presetName: AVAssetExportPresetHighestQuality)
        else {
            throw SegmentError.exportUnavailable
        }
        // Re-encode joins to avoid compressed samples leaking across pause boundaries.
        // With a static tail, source timestamps can stop before the last composition edit.
        if holdsLastFrame {
            exporter.videoComposition = try await timedComposition(composition, frameDuration)
        } else {
            exporter.videoComposition = try await AVVideoComposition.videoComposition(
                withPropertiesOf: composition)
        }
        // The last audio sample may round just past the video boundary.
        exporter.timeRange = CMTimeRange(start: .zero, duration: cursor)
        try await export(exporter, to: destination) { fraction in
            progress(audioShare + (1 - audioShare) * fraction)
        }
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
            let video = try await AVMutableVideoComposition.videoComposition(
                withPropertiesOf: asset)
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
