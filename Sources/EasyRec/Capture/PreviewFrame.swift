import ScreenCaptureKit
import VideoToolbox

/// Use the picker's stream grant. The separate screenshot API may require broader access.
final class PreviewFrame: NSObject, SCStreamOutput, SCStreamDelegate {
    private let frames = AsyncThrowingStream<CGImage, Error>.makeStream()

    static func configuration(size: CaptureGeometry, region: CGRect?, showsCursor: Bool)
        -> SCStreamConfiguration
    {
        let config = SCStreamConfiguration()
        let scale = min(1, 600 / Double(size.width), 336 / Double(size.height))
        config.width = max(2, Int(Double(size.width) * scale) / 2 * 2)
        config.height = max(2, Int(Double(size.height) * scale) / 2 * 2)
        if let region { config.sourceRect = region }
        config.showsCursor = showsCursor
        config.minimumFrameInterval = CMTime(value: 1, timescale: 5)
        return config
    }

    func capture(filter: SCContentFilter, size: CaptureGeometry, region: CGRect?, showsCursor: Bool)
        async throws -> CGImage
    {
        let configuration = Self.configuration(size: size, region: region, showsCursor: showsCursor)
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
        try await stream.startCapture()
        var iterator = frames.stream.makeAsyncIterator()
        let frame = try await iterator.next()
        try await stream.stopCapture()
        guard let frame else { throw CancellationError() }
        return frame
    }

    func stream(
        _ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        guard let buffer = sample.imageBuffer else { return }
        if let image = Self.image(from: buffer) { frames.continuation.yield(image) }
        frames.continuation.finish()
    }

    static func image(from buffer: CVPixelBuffer) -> CGImage? {
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        return image
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        frames.continuation.finish(throwing: error)
    }
}
