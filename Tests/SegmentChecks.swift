import AVFoundation

@main
struct SegmentChecks {
    @MainActor
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        for (fps, count) in [(30, 1), (30, 2), (60, 2)] {
            let held = root.appendingPathComponent("held-\(fps).mp4")
            let name = "saved-\(fps)-\(count).mp4"
            let session = try RecordingSegments(
                destination: root.appendingPathComponent(name), framesPerSecond: fps)
            for _ in 0..<count {
                let file = session.nextURL
                try FileManager.default.copyItem(at: held, to: file)
                session.append(file, bytes: 100)
            }
            let output = try await session.save()
            let seconds = try await AVURLAsset(url: output).load(.duration).seconds
            precondition(abs(seconds - Double(count * 3)) < 0.05, "Static tail was lost")
        }

        let first = root.appendingPathComponent("first.mp4")
        let silent = root.appendingPathComponent("silent.mp4")
        let second = root.appendingPathComponent("second.mp4")
        let destination = root.appendingPathComponent("joined.mp4")
        try await RecordingSegments.concatenate([first, silent, second], to: destination)
        let asset = AVURLAsset(url: destination)
        let duration = try await asset.load(.duration).seconds
        precondition(abs(duration - 3) < 0.1, "Paused time leaked into exported timeline")
        let videos = try await asset.loadTracks(withMediaType: .video)
        let audios = try await asset.loadTracks(withMediaType: .audio)
        precondition(videos.count == 1 && audios.count == 2, "Video or audio tracks were lost")
        for track in audios {
            let range = try await track.load(.timeRange)
            precondition(range.end.seconds > 2.8, "Audio did not survive the silent middle segment")
        }

        let systemOnly = root.appendingPathComponent("system.mp4")
        try await RecordingSegments.concatenate(
            [first, systemOnly, second], to: root.appendingPathComponent("muted.mp4"))

        let tone = root.appendingPathComponent("tone.mp4")
        let restored = root.appendingPathComponent("restored.mp4")
        try await RecordingSegments.concatenate(
            [tone, silent, restored], to: root.appendingPathComponent("mic-only.mp4"))

        // Passthrough trimming can retain compressed GOP samples outside an edit.
        // Joining those edits must produce a clean timeline for other MP4 players.
        let trimmed = root.appendingPathComponent("trimmed.mp4")
        let edit = AVMutableComposition()
        let source = AVURLAsset(url: first)
        let sourceTrack = try await source.loadTracks(withMediaType: .video)[0]
        let targetTrack = edit.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid)!
        try targetTrack.insertTimeRange(
            CMTimeRange(
                start: .zero,
                duration: CMTime(seconds: 0.7, preferredTimescale: 600)), of: sourceTrack, at: .zero
        )
        let trimExport = AVAssetExportSession(
            asset: edit, presetName: AVAssetExportPresetPassthrough)!
        try await trimExport.export(to: trimmed, as: .mp4)
        let joinedTrim = root.appendingPathComponent("trimmed-joined.mp4")
        try await RecordingSegments.concatenate([trimmed, trimmed], to: joinedTrim)
        let trimDuration = try await AVURLAsset(url: joinedTrim).load(.duration).seconds
        precondition(abs(trimDuration - 1.4) < 0.1)
        let single = try RecordingSegments(destination: root.appendingPathComponent("single.mp4"))
        let part = single.nextURL
        try FileManager.default.copyItem(at: first, to: part)
        single.append(part, bytes: 100)
        let saved = try await single.save()
        precondition(FileManager.default.fileExists(atPath: saved.path))
        precondition(!FileManager.default.fileExists(atPath: single.directory.path))

        let collision = try RecordingSegments(
            destination: root.appendingPathComponent("existing.mp4"))
        try Data("existing recording".utf8).write(to: collision.destination)
        let retained = collision.nextURL
        try FileManager.default.copyItem(at: first, to: retained)
        collision.append(retained, bytes: 100)
        do {
            _ = try await collision.save()
            fatalError("Existing destination was replaced")
        } catch {
            precondition(
                FileManager.default.fileExists(atPath: retained.path),
                "Failed save lost the source segment")
            let original = try String(contentsOf: collision.destination, encoding: .utf8)
            precondition(original == "existing recording")
        }
        let alternate = root.appendingPathComponent("alternate", isDirectory: true)
        try FileManager.default.createDirectory(at: alternate, withIntermediateDirectories: false)
        let occupied = alternate.appendingPathComponent("existing.mp4")
        try Data("other recording".utf8).write(to: occupied)
        let retried = try await collision.save(to: RecordingSegments.availableDestination(occupied))
        precondition(retried.lastPathComponent == "existing-2.mp4")
        let other = try String(contentsOf: occupied, encoding: .utf8)
        precondition(other == "other recording")
        let recoveredDuration = try await AVURLAsset(url: retried).load(.duration).seconds
        precondition(abs(recoveredDuration - 1) < 0.1, "Retry lost the original segment")

        let multi = try RecordingSegments(destination: root.appendingPathComponent("multi.mp4"))
        for source in [tone, silent, restored] {
            let part = multi.nextURL
            try FileManager.default.copyItem(at: source, to: part)
            multi.append(part, bytes: 100)
        }
        try Data("occupied".utf8).write(to: multi.destination)
        do {
            _ = try await multi.save()
            fatalError("Export replaced an existing MP4")
        } catch {
            let original = try String(contentsOf: multi.destination, encoding: .utf8)
            precondition(original == "occupied")
            precondition(multi.files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        }
        var updates: [Double] = []
        let recovered = try await multi.save(
            to: multi.directory.appendingPathComponent("recovered.mp4")
        ) {
            updates.append($0)
        }
        precondition(
            updates.first == 0 && updates.last == 1 && updates.allSatisfy { (0...1).contains($0) })
        let joinedDuration = try await AVURLAsset(url: recovered).load(.duration).seconds
        precondition(abs(joinedDuration - 3) < 0.1, "Retry lost one or more segments")
        precondition(multi.files.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        print(
            "PASS: Single and multi-segment retry, progress and occupied destination preservation")
        print(
            "PASS: Segment concatenation, two audio tracks, silent gap, single-file save and failure preservation"
        )
    }
}
