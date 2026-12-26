import AVFoundation

/// Read metadata and a small preview on demand. Nothing extra goes into the history index.
struct RecordingDetails {
    let bytes: Int?
    var resolution: String?
    var thumbnail: CGImage?
    var duration: TimeInterval?

    static func load(_ url: URL) async -> RecordingDetails {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true else { return RecordingDetails(bytes: nil) }
        var result = RecordingDetails(bytes: values?.fileSize)
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first else {
            return result
        }
        result.duration = try? await asset.load(.duration).seconds
        if let size = try? await track.load(.naturalSize),
            let transform = try? await track.load(.preferredTransform)
        {
            let pixels = size.applying(transform)
            result.resolution = "\(Int(abs(pixels.width))) × \(Int(abs(pixels.height)))"
        }
        guard !Task.isCancelled else { return result }
        let image = AVAssetImageGenerator(asset: asset)
        image.appliesPreferredTrackTransform = true
        image.maximumSize = CGSize(width: 256, height: 144)
        result.thumbnail = try? await image.image(at: .zero).image
        return result
    }
}
