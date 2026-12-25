import AVFoundation
import ScreenCaptureKit

/// Each enabled audio track gets its own observer for the lifetime of the current segment.
/// Only the peak crosses queues. Samples stay in the stream's callback.
final class RecordingAudioMeter: NSObject, SCStreamOutput {
    private let lock = NSLock()
    private var peak: Double = 0
    private var updated: TimeInterval = 0

    static func attach(to stream: SCStream, type: SCStreamOutputType) -> RecordingAudioMeter? {
        let meter = RecordingAudioMeter()
        do {
            try stream.addStreamOutput(
                meter, type: type, sampleHandlerQueue: DispatchQueue(label: "EasyRec.level"))
            return meter
        } catch {
            // An unavailable meter should not prevent recording.
            return nil
        }
    }

    func stream(
        _ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        observe(sampleBuffer, at: ProcessInfo.processInfo.systemUptime)
    }

    func observe(_ sample: CMSampleBuffer, at time: TimeInterval) {
        guard let format = sample.formatDescription?.audioStreamBasicDescription,
            format.mFormatID == kAudioFormatLinearPCM
        else { return }
        let level = try? sample.withAudioBufferList { buffers, _ in
            var amplitude = 0.0
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                let bytes = UnsafeRawBufferPointer(start: data, count: Int(buffer.mDataByteSize))
                if format.mFormatFlags & kAudioFormatFlagIsFloat != 0
                    && format.mBitsPerChannel == 32
                {
                    for x in bytes.bindMemory(to: Float.self) {
                        amplitude = max(amplitude, abs(Double(x)))
                    }
                } else if format.mFormatFlags & kAudioFormatFlagIsFloat != 0
                    && format.mBitsPerChannel == 64
                {
                    for x in bytes.bindMemory(to: Double.self) {
                        amplitude = max(amplitude, abs(x))
                    }
                } else if format.mBitsPerChannel == 16 {
                    for x in bytes.bindMemory(to: Int16.self) {
                        amplitude = max(amplitude, abs(Double(x)) / 32768)
                    }
                } else if format.mBitsPerChannel == 32 {
                    for x in bytes.bindMemory(to: Int32.self) {
                        amplitude = max(amplitude, abs(Double(x)) / 2_147_483_648)
                    }
                }
            }
            // Map -60 ... 0 dBFS to the visible bar.
            return min(1, (log10(max(0.001, amplitude)) + 3) / 3)
        }
        guard let level else { return }
        lock.withLock {
            peak = max(level, decayed(at: time))
            updated = time
        }
    }

    func level(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Double {
        lock.withLock { decayed(at: time) }
    }

    // Decay even when the stream stops sending buffers during silence.
    private func decayed(at time: TimeInterval) -> Double {
        max(0, peak - 2.5 * max(0, time - updated))
    }
}
