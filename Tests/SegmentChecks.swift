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

        try await checkRecovery(in: root)
        let first = root.appendingPathComponent("first.mp4")
        let silent = root.appendingPathComponent("silent.mp4")
        let second = root.appendingPathComponent("second.mp4")
        let info = await RecordingDetails.load(first)
        precondition(info.resolution == "320 × 180" && (info.bytes ?? 0) > 0)
        guard let thumbnail = info.thumbnail else { fatalError("No video thumbnail") }
        precondition(thumbnail.width <= 256 && thumbnail.height <= 144)
        precondition(abs((info.duration ?? 0) - 1) < 0.1)
        let missing = await RecordingDetails.load(root.appendingPathComponent("unavailable.mp4"))
        precondition(missing.bytes == nil && missing.thumbnail == nil)
        print("PASS: History metadata, bounded video thumbnails and missing files")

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

        do {
            _ = try await RecordingSegments.trim(destination, from: 2, to: 1)
            fatalError("Reversed trim range accepted")
        } catch {}
        let copy = try await RecordingSegments.trim(destination, from: 0.25, to: 2.75)
        let trimmedAsset = AVURLAsset(url: copy)
        let clipDuration = try await trimmedAsset.load(.duration).seconds
        let tracks = try await trimmedAsset.loadTracks(withMediaType: .audio)
        precondition(abs(clipDuration - 2.5) < 0.05 && tracks.count == 2)
        precondition(FileManager.default.fileExists(atPath: destination.path))
        let duplicate = try await RecordingSegments.trim(destination, from: 1.1, to: 1.8)
        precondition(duplicate.lastPathComponent == "joined-trim-2.mp4")
        let originalDuration = try await AVURLAsset(url: destination).load(.duration).seconds
        precondition(abs(originalDuration - 3) < 0.1)
        let still = root.appendingPathComponent("saved-30-1.mp4")
        let stillClip = try await RecordingSegments.trim(still, from: 1.3, to: 2.5)
        let heldDuration = try await AVURLAsset(url: stillClip).load(.duration).seconds
        precondition(abs(heldDuration - 1.2) < 0.05)
        print("PASS: Trim between keyframes, preserve both audio tracks and keep original files")

        let systemOnly = root.appendingPathComponent("system.mp4")
        try await RecordingSegments.concatenate(
            [first, systemOnly, second], to: root.appendingPathComponent("muted.mp4"))

        let restarts = [0, 25, 25, 180].map { root.appendingPathComponent("restart-\($0).mp4") }
        // Consecutive exports in one process exposed intermittent silence and stalls.
        for index in 1...12 {
            try await RecordingSegments.concatenate(
                restarts, to: root.appendingPathComponent("restarts-\(index).mp4"))
        }
        let ending = root.appendingPathComponent("ending.mp4")
        // Retry a single take whose microphone outlasts the last picture.
        let tail = try RecordingSegments(
            destination: root.appendingPathComponent("ending-single.mp4"), framesPerSecond: 60)
        let sourcePart = tail.nextURL
        try FileManager.default.copyItem(at: ending, to: sourcePart)
        tail.append(sourcePart, bytes: 100)
        do {
            _ = try await tail.save(to: ending)
            fatalError("Single-take export replaced its occupied destination")
        } catch {
            precondition(FileManager.default.fileExists(atPath: sourcePart.path))
        }
        let singleTail = AVURLAsset(url: try await tail.save())
        for track in try await singleTail.load(.tracks) {
            let range = try await track.load(.timeRange)
            precondition(abs(range.end.seconds - 1.25) < 1.0 / 60, "Incorrect single-take duration")
        }
        precondition(!FileManager.default.fileExists(atPath: tail.directory.path))
        let slow = root.appendingPathComponent("slow.mp4")
        try await RecordingSegments.concatenate(
            [ending, ending, slow], to: root.appendingPathComponent("ending-joined.mp4"))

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
        let reserved = RecordingSegments.availableDestination(
            single.destination, reservingSegments: true)
        precondition(reserved.lastPathComponent == "single-2.mp4")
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
        for directory in [root, multi.directory] {
            let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            precondition(
                !files.contains { $0.hasSuffix(".m4a") }, "Temporary audio left after export")
        }
        print(
            "PASS: Single and multi-segment retry, progress and occupied destination preservation")
        print(
            "PASS: Segment concatenation, two audio tracks, silent gap, single-file save and failure preservation"
        )
    }

    @MainActor
    static func checkRecovery(in root: URL) async throws {
        let suite = "EasyRec.Recovery.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = PendingRecording(
            destination: root.appendingPathComponent("aborted.mp4"), framesPerSecond: 60)
        let second = PendingRecording(
            destination: root.appendingPathComponent("other.mp4"), framesPerSecond: 30)
        PendingRecording.save([first, second], to: defaults)
        let restored = PendingRecording.load(from: UserDefaults(suiteName: suite)!)
        precondition(restored.map(\.id) == [first.id, second.id])
        precondition(restored[0].framesPerSecond == 60)
        let fm = FileManager.default
        try fm.createDirectory(at: first.directory, withIntermediateDirectories: true)
        for name in ["part-10.mp4", "part-2.mp4", "unrelated.mp4"] {
            try fm.copyItem(
                at: root.appendingPathComponent("silent.mp4"),
                to: first.directory.appendingPathComponent(name))
        }
        let invalid = first.directory.appendingPathComponent("part-11.mp4")
        try Data("unfinalized".utf8).write(to: invalid)
        let session = try await restored[0].loadSegments()
        precondition(session.files.map(\.lastPathComponent) == ["part-2.mp4", "part-10.mp4"])
        precondition(session.skippedParts == 1 && session.bytes > 0)
        let saved = try await session.save()
        let duration = try await AVURLAsset(url: saved).load(.duration).seconds
        precondition(abs(duration - 2) < 0.1)
        precondition(fm.fileExists(atPath: invalid.path))
        precondition(
            fm.fileExists(atPath: first.directory.appendingPathComponent("unrelated.mp4").path))
        PendingRecording.save([second], to: defaults)
        precondition(PendingRecording.load(from: defaults).map(\.id) == [second.id])
        precondition(RecordingSpace(bytes: 999_999_999).isLow)
        precondition(!RecordingSpace(bytes: 1_000_000_000).isLow)
        let space = await RecordingSpace.read(in: root.appendingPathComponent("not-created"))
        precondition(space != nil)
        print("PASS: Restart recovery, ordered clips, preserved unreadable files and disk space")
    }
}
