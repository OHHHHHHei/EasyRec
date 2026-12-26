import AVFoundation

/// Render each track once, at normal speed. A continuous lossless source keeps the
/// video export out of the offline mixer used by scaled or gapped audio edits.
final class AudioJoin {
    struct Source {
        let track: AVAssetTrack
        let range: CMTimeRange
    }

    struct Part {
        let asset: AVAsset
        let tracks: [Source]
        let video: CMTimeRange
        let start: CMTime
    }

    private typealias Frame = SIMD2<Float>
    private static let rate = 48_000
    private static let maxGap = rate * 45 / 1000
    private static let block = 8192
    private static let fade = rate / 2000  // Half a millisecond at a stream change.
    private let output: AVAudioFile
    private let buffer: AVAudioPCMBuffer

    private init(url: URL) throws {
        output = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatAppleLossless, AVEncoderBitDepthHintKey: 16,
                AVNumberOfChannelsKey: 2, AVSampleRateKey: Self.rate,
            ], commonFormat: .pcmFormatFloat32, interleaved: true)
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: output.processingFormat, frameCapacity: AVAudioFrameCount(Self.block))
        else { throw CocoaError(.fileWriteUnknown) }
        self.buffer = buffer
    }

    static func render(
        _ parts: [Part], track index: Int, to url: URL,
        progress: @MainActor (Double) -> Void
    ) async throws {
        guard let last = parts.last else { return }
        let total = Double(frames(last.start + last.video.duration))
        let writer = try AudioJoin(url: url)
        defer { writer.output.close() }
        for (i, part) in parts.enumerated() {
            // Round cumulative boundaries so sub-sample errors never add up across takes.
            let start = frames(part.start)
            let count = frames(part.start + part.video.duration) - start
            if index < part.tracks.count {
                try await writer.append(
                    part, source: part.tracks[index], count: count,
                    adjacent: i > 0 && index < parts[i - 1].tracks.count, last: i == parts.count - 1
                ) { written in
                    await progress(Double(start + written) / total)
                }
            } else {
                try writer.silence(count)
            }
            await progress(Double(start + count) / total)
        }
    }

    private static func frames(_ time: CMTime) -> Int {
        Int(time.convertScale(CMTimeScale(rate), method: .roundHalfAwayFromZero).value)
    }

    private func append(
        _ part: Part, source: Source, count: Int, adjacent: Bool, last: Bool,
        progress: (Int) async -> Void
    ) async throws {
        let audio = source.range.intersection(part.video)
        guard !audio.isEmpty else {
            try silence(count)
            return
        }
        let reader = try AVAssetReader(asset: part.asset)
        reader.timeRange = audio
        let output = AVAssetReaderTrackOutput(
            track: source.track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
                AVNumberOfChannelsKey: 2, AVSampleRateKey: Self.rate,
            ])

        var written = 0
        var pending: [Frame] = []
        var nextProgress = Self.rate * 5
        // Limit both repairs together to 5% of this take.
        let budget = Self.frames(audio.duration) / 20
        let tail = Self.frames(part.video.end - audio.end)
        let extendEnd = !last && tail <= min(budget, Self.maxGap) ? tail : 0

        func prepareStart() {
            if adjacent { Self.fillStart(&pending, budget: budget - extendEnd) }
            if part.start > .zero { Self.fadeEdge(&pending, fromStart: true) }
        }

        func consume(_ sample: CMSampleBuffer) throws {
            let start = Self.frames(sample.presentationTimeStamp - part.video.start)
            let offset = start - (written + pending.count)
            if offset > 0 {
                if offset > Self.maxGap {
                    try write(pending[...])
                    try silence(offset)
                    written = start
                    pending.removeAll(keepingCapacity: true)
                } else {
                    pending.append(contentsOf: repeatElement(.zero, count: offset))
                }
            }
            try sample.withAudioBufferList { buffers, _ in
                let bytes = UnsafeRawBufferPointer(
                    start: buffers[0].mData, count: Int(buffers[0].mDataByteSize))
                let samples = bytes.bindMemory(to: Frame.self).dropFirst(max(0, -offset))
                pending.append(contentsOf: samples.prefix(max(0, count - written - pending.count)))
            }
            // Keep the last edge in memory until the actual end is known.
            while pending.count >= Self.block + Self.maxGap {
                if written == 0 { prepareStart() }
                try write(pending.prefix(Self.block))
                pending.removeFirst(Self.block)
                written += Self.block
            }
        }

        func reportProgress() async {
            if written >= nextProgress {
                await progress(written)
                nextProgress = written + Self.rate * 5
            }
        }

        if #available(macOS 26, *) {
            let provider = reader.outputProvider(for: output)
            try reader.start()
            while let sample = try await provider.next() {
                try sample.withUnsafeSampleBuffer { try consume($0) }
                await reportProgress()
            }
        } else {
            reader.add(output)
            guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
            while let sample = output.copyNextSampleBuffer() {
                try consume(sample)
                await reportProgress()
            }
            if let error = reader.error { throw error }
        }

        if written == 0 { prepareStart() }
        let gap = count - written - pending.count
        if gap > 0, gap <= extendEnd, gap <= pending.count {
            pending.append(contentsOf: pending.suffix(gap).reversed())
        }
        if !last { Self.fadeEdge(&pending, fromStart: false) }
        try write(pending[...])
        try silence(count - written - pending.count)
    }

    /// Mirror only the short missing edge. The original samples retain their
    /// timestamps and pitch. Never use samples from the other side of a mute.
    private static func fillStart(_ samples: inout [Frame], budget: Int) {
        // AAC pre-echo can cross the noise floor before the real onset.
        // Allow 1 ms to detect a waveform starting at the limit of the repair window.
        let probe = samples.prefix(maxGap + rate / 1000)
        func level(_ frame: Frame) -> Float { max(abs(frame.x), abs(frame.y)) }
        let threshold = max(0.001, probe.reduce(Float.zero) { max($0, level($1)) } / 16)
        guard let first = probe.firstIndex(where: { level($0) > threshold }),
            first >= rate / 1000, first <= budget
        else { return }
        let length = min(first, maxGap)
        guard first + length <= samples.count else { return }
        for i in 0..<length { samples[first - i - 1] = samples[first + i] }
    }

    // Bring unrelated waveform phases together at zero to avoid a click.
    private static func fadeEdge(_ samples: inout [Frame], fromStart: Bool) {
        for i in 0..<min(fade, samples.count) {
            let index = fromStart ? i : samples.count - 1 - i
            samples[index] *= Float(i) / Float(fade)
        }
    }

    private func write(_ samples: ArraySlice<Frame>) throws {
        var remaining = samples
        while !remaining.isEmpty {
            let block = remaining.prefix(Self.block)
            buffer.frameLength = AVAudioFrameCount(block.count)
            block.withUnsafeBytes { bytes in
                UnsafeMutableRawPointer(buffer.floatChannelData![0]).copyMemory(
                    from: bytes.baseAddress!, byteCount: bytes.count)
            }
            try output.write(from: buffer)
            remaining = remaining.dropFirst(block.count)
        }
    }

    private func silence(_ count: Int) throws {
        guard count > 0 else { return }
        let zeros = [Frame](repeating: .zero, count: min(Self.block, count))
        for offset in stride(from: 0, to: count, by: Self.block) {
            try write(zeros.prefix(count - offset))
        }
    }
}
