import AVFoundation

/// ScreenCaptureKit can finish audio before video and start the next AAC track
/// with both an empty edit and silent PCM. Correct only short gaps at a join.
enum AudioJoin {
    private static let maxGap = CMTime(value: 45, timescale: 1000)
    private static let window = CMTime(value: 1200, timescale: 1000)

    static func insert(
        _ source: AVAssetTrack, from asset: AVAsset, video: CMTimeRange,
        into track: AVMutableCompositionTrack, at cut: CMTime, adjacent: Bool, isLast: Bool
    ) async throws {
        let audio = try await source.load(.timeRange).intersection(video)
        guard !audio.isEmpty else { return }
        let offset = audio.start - video.start
        // An absent track represents a muted take. Keep it silent, even when very short.
        var start = audio.start
        if adjacent, offset <= maxGap {
            let probe = CMTimeRange(start: audio.start, duration: min(audio.duration, maxGap))
            if let onset = try? await firstSignal(in: asset, track: source, range: probe),
                onset >= audio.start, onset - video.start <= maxGap
            {
                start = onset
            }
        }

        // Fit each side to its own video boundary. Never move audio from one
        // take into another, or carry the timing adjustment past this take.
        let head = start - video.start
        let tail = video.end - audio.end
        let leading = adjacent && head <= maxGap && head.seconds >= 0.001 ? head : .zero
        let trailing = !isLast && tail <= maxGap ? tail : .zero
        let use = CMTimeRange(start: leading > .zero ? start : audio.start, end: audio.end)
        let at = leading > .zero ? cut : cut + offset
        let correction = leading + trailing
        guard correction > .zero, correction.seconds <= use.duration.seconds * 0.05 else {
            try track.insertTimeRange(audio, of: source, at: cut + offset)
            return
        }

        try track.insertTimeRange(use, of: source, at: at)
        if use.duration <= window + window {
            // Render short takes in one pass to avoid a second time-pitch transition.
            track.scaleTimeRange(
                CMTimeRange(start: at, duration: use.duration),
                toDuration: use.duration + correction)
        } else {
            // For long recordings only the edges need processing. Change the end first.
            if trailing > .zero {
                track.scaleTimeRange(
                    CMTimeRange(start: at + use.duration - window, duration: window),
                    toDuration: window + trailing)
            }
            if leading > .zero {
                track.scaleTimeRange(
                    CMTimeRange(start: at, duration: window),
                    toDuration: window + leading)
            }
        }
    }

    private static func firstSignal(in asset: AVAsset, track: AVAssetTrack, range: CMTimeRange)
        async throws -> CMTime?
    {
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = range
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false,
            ])
        if #available(macOS 26, *) {
            let provider = reader.outputProvider(for: output)
            try reader.start()
            while let buffer = try await provider.next() {
                if let time = try buffer.withUnsafeSampleBuffer({ try firstSignal($0) }) {
                    return time
                }
            }
        } else {
            reader.add(output)
            reader.startReading()
            while let buffer = output.copyNextSampleBuffer() {
                if let time = try firstSignal(buffer) { return time }
            }
        }
        return nil
    }

    private static func firstSignal(_ sample: CMSampleBuffer) throws -> CMTime? {
        guard let format = sample.formatDescription?.audioStreamBasicDescription else { return nil }
        return try sample.withAudioBufferList { buffers, _ in
            let buffer = buffers[0]
            let bytes = UnsafeRawBufferPointer(
                start: buffer.mData, count: Int(buffer.mDataByteSize))
            let samples = bytes.bindMemory(to: Int16.self)
            // About -60 dBFS on either interleaved channel.
            guard let i = samples.firstIndex(where: { $0.magnitude > 32 }) else { return nil }
            return sample.presentationTimeStamp
                + CMTime(
                    value: Int64(i / Int(format.mChannelsPerFrame)),
                    timescale: Int32(format.mSampleRate))
        }
    }
}
