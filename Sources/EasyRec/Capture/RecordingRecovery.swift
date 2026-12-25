import AVFoundation

/// Keep the original destination even when a later recording uses a different folder.
struct PendingRecording: Codable, Identifiable {
    let destination: URL
    let framesPerSecond: Int
    var id: URL { destination }
    var directory: URL { destination.deletingPathExtension().appendingPathExtension("segments") }
    private static let key = "pendingRecordings"

    static func load(from defaults: UserDefaults = .standard) -> [Self] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? PropertyListDecoder().decode([Self].self, from: data)) ?? []
    }

    static func save(_ items: [Self], to defaults: UserDefaults = .standard) {
        defaults.set(try? PropertyListEncoder().encode(items), forKey: key)
    }

    /// A crash may leave an unfinished last MP4. Only consume readable video parts.
    @MainActor
    func loadSegments() async throws -> RecordingSegments {
        let candidates = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]
        ).filter {
            $0.lastPathComponent.range(of: #"^part-[1-9][0-9]*\.mp4$"#, options: .regularExpression)
                != nil
        }
        .sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
        let result = RecordingSegments(reopening: self)
        for url in candidates {
            let asset = AVURLAsset(url: url)
            guard
                let metadata = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                metadata.isRegularFile == true,
                let track = try? await asset.loadTracks(withMediaType: .video).first,
                let range = try? await track.load(.timeRange),
                range.duration.isNumeric, range.duration > .zero
            else { continue }
            result.append(url, bytes: metadata.fileSize ?? 0)
        }
        result.skippedParts = candidates.count - result.files.count
        return result
    }
}

struct RecordingSpace: Equatable {
    let bytes: Int64
    var isLow: Bool { bytes < 1_000_000_000 }
    var label: String {
        let value = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return localized("剩余 \(value)", "\(value) free")
    }

    // The default Movies/EasyRec folder may not have been created yet.
    static func read(in folder: URL) async -> Self? {
        let target =
            FileManager.default.fileExists(atPath: folder.path)
            ? folder : folder.deletingLastPathComponent()
        let values = try? URL(fileURLWithPath: target.path).resourceValues(
            forKeys: [.volumeAvailableCapacityKey])
        guard let bytes = values?.volumeAvailableCapacity else { return nil }
        return Self(bytes: Int64(bytes))
    }
}
