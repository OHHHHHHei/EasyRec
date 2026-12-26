import AVFoundation
import AppKit
import ScreenCaptureKit

private struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

/// The only capture source is a nonactivating panel outside every display.
@MainActor
private final class TestPattern: NSView {
    var position: CGFloat = 0
    var borders: [CGRect] = []
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        bounds.insetBy(dx: 8, dy: 0).clip()
        NSColor.systemBlue.setFill()
        bounds.fill()
        NSColor.white.setFill()
        NSRect(x: position, y: 0, width: 40, height: bounds.height).fill()
        NSColor.red.setFill()
        for edge in borders { edge.fill() }
    }

    func animate() async throws {
        for step in 0..<24 {
            position = CGFloat(30 + step * 16)
            needsDisplay = true
            displayIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}

@main
@MainActor
struct LiveCaptureChecks {
    static let recorder = RecorderModel.shared

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task {
            do {
                try await run()
                exit(0)
            } catch {
                print("FAIL: \(error)")
                exit(1)
            }
        }
        app.run()
    }

    static func wait(for phase: RecordingPhase) async throws {
        let deadline = ContinuousClock.now + .seconds(20)
        while recorder.phase != phase {
            guard recorder.phase != .idle, ContinuousClock.now < deadline else {
                throw Failure(recorder.issue ?? "Expected \(phase), got \(recorder.phase)")
            }
            try await Task.sleep(for: .milliseconds(40))
        }
    }

    static func run() async throws {
        let mode = CommandLine.arguments[1]
        if mode == "recover" {
            guard let item = recorder.recoveries.first else {
                throw Failure("No pending recording after relaunch")
            }
            let savedPart = item.directory.appendingPathComponent("part-1.mp4")
            let original = try await AVURLAsset(url: savedPart).load(.duration)
            await recorder.recover(item)
            guard let file = recorder.lastRecording, recorder.recoveries.isEmpty else {
                throw Failure(recorder.issue ?? "Recovery did not finish")
            }
            let restored = try await AVURLAsset(url: file).load(.duration)
            guard abs(restored.seconds - original.seconds) < 0.1, original.seconds > 0.5 else {
                throw Failure("Recovery lost recorded time")
            }
            let history = recorder.recentRecordings
            guard history.entries.count == 4, history.entries.first?.url == file else {
                throw Failure("Missing saved or recovered files in history after restart")
            }
            history.clear()
            guard FileManager.default.fileExists(atPath: file.path) else {
                throw Failure("Clearing history removed the recording")
            }
            print("PASS: Recovered a completed MP4 after process exit and cleared history")
            return
        }

        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 480, height: 270),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isExcludedFromWindowsMenu = true
        panel.hasShadow = false
        panel.title = "EasyRec Test Pattern"
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let pattern = TestPattern(frame: CGRect(origin: .zero, size: panel.frame.size))
        panel.contentView = pattern
        // Some multi-display setups stop delivering frames for fully offscreen windows.
        // Only the transparent margin overlaps a display, behind the desktop, without a shadow.
        guard let left = NSScreen.screens.min(by: { $0.frame.minX < $1.frame.minX }) else {
            throw Failure("An active graphical session is required")
        }
        panel.setFrameOrigin(
            CGPoint(x: left.frame.minX - panel.frame.width + 2, y: left.frame.midY - 135))
        let painted = panel.frame.insetBy(dx: 8, dy: 0)
        guard !NSScreen.screens.contains(where: { $0.frame.intersects(painted) }) else {
            throw Failure("Test panel is on a physical display")
        }
        panel.orderBack(nil)
        defer { panel.orderOut(nil) }
        panel.display()
        try await Task.sleep(for: .milliseconds(200))
        let content = try await SCShareableContent.currentProcess
        guard
            let window = content.windows.first(where: {
                $0.windowID == CGWindowID(panel.windowNumber)
                    && $0.owningApplication?.processID == getpid()
            })
        else { throw Failure("WindowServer did not return the test panel") }

        var settings = RecorderPreferences()
        let silent = RecordingPreset(
            quality: .standard, systemAudio: false, microphone: false, showsCursor: false,
            autoHideToolbar: false, stopAfterMinutes: 1)
        let displayID = "Test Display"
        let scale = Double(SCContentFilter(desktopIndependentWindow: window).pointPixelScale)
        let sizing = RegionSizing(
            bounds: pattern.bounds, scale: scale, maxEdge: silent.quality.rawValue)
        let requested = CaptureGeometry(width: Int(384 * scale), height: Int(216 * scale))
        if mode == "record" {
            recorder.savedPresets.save(silent, as: "Silent")
            guard let rect = sizing.region(requested, around: .zero) else {
                throw Failure("Precise crop unavailable")
            }
            var saved = SavedRegions(display: displayID)
            saved.save(rect, as: "Demo")
        }
        guard let preset = recorder.savedPresets.named("Silent"), preset.options == silent,
            let crop = SavedRegions(display: displayID).items.first?.rect
        else { throw Failure("Missing saved crop or preset") }
        settings.preset = preset.options
        settings.naming = RecordingName(prefix: "Demo", dateStyle: .none)
        recorder.preferences = settings
        recorder.selectTestWindow(window, crop: crop)
        guard let size = recorder.targetPixelSize, size == requested else {
            throw Failure("Incorrect exact output size")
        }
        // Paint the outline into our test source instead of showing real overlay panels.
        pattern.borders = OutlineGeometry.edges(of: crop, on: pattern.bounds).map { edge in
            CGRect(
                x: edge.minX, y: pattern.bounds.height - edge.maxY, width: edge.width,
                height: edge.height)
        }
        print("PASS: Loaded a custom preset and exact region for \(mode)")
        let motion = Task { try await pattern.animate() }
        await recorder.start()
        try await wait(for: .recording)
        try await motion.value
        await recorder.togglePause()
        try await wait(for: .paused)
        guard recorder.space != nil else { throw Failure("No disk space reading") }
        if mode == "interrupt" {
            // Exit after the first finalized segment, before a normal stop/export.
            guard recorder.recoveries.count == 1 else { throw Failure("Missing recovery entry") }
            UserDefaults.standard.synchronize()
            return
        }
        let frozen = recorder.duration
        try await Task.sleep(for: .seconds(1))
        guard recorder.duration == frozen else { throw Failure("Pause clock advanced") }
        let resumedMotion = Task { try await pattern.animate() }
        await recorder.togglePause()
        try await wait(for: .recording)
        try await resumedMotion.value
        try await Task.sleep(for: .seconds(4))
        guard let estimate = recorder.recordingEstimate, estimate.seconds > 0,
            estimate.seconds <= 60 - recorder.duration
        else { throw Failure("Expected a running estimate within the auto-stop limit") }
        print("PASS: Remaining time uses the active recording clock after resume")
        await recorder.stop()
        try await wait(for: .idle)
        guard recorder.recoveries.isEmpty else { throw Failure("Saved session still pending") }
        try await checkMovie(size: size, seconds: recorder.duration)
        print("PASS: Cropped live capture, pause, resume and static ending")
        guard let demo = recorder.lastRecording, demo.lastPathComponent == "Demo.mp4" else {
            throw Failure("Custom filename was ignored")
        }
        try recorder.renameRecording(demo, to: "First take")
        guard let first = recorder.lastRecording, recorder.canRecordAgain,
            recorder.recentRecordings.entries.first?.url == first
        else { throw Failure("Missing first take or repeat target") }
        await recorder.recordAgain()
        try await wait(for: .recording)
        guard recorder.systemMeter == nil, recorder.micMeter == nil else {
            throw Failure("Meters attached to disabled audio sources")
        }
        try await pattern.animate()
        await recorder.stop()
        try await wait(for: .idle)
        try await checkMovie(size: size, seconds: recorder.duration)
        guard recorder.lastRecording != first, FileManager.default.fileExists(atPath: first.path),
            recorder.recentRecordings.entries.count == 2
        else { throw Failure("Repeat did not preserve both takes") }
        print("PASS: Same crop, two files, rename and recent recordings")
        await recorder.trimRecording(first, from: 0.3, to: 3.2)
        try await checkMovie(size: size, seconds: 2.9)
        guard let copy = recorder.lastRecording, copy != first,
            FileManager.default.fileExists(atPath: first.path),
            recorder.recentRecordings.entries.first?.url == copy
        else { throw Failure("Trim did not preserve the original and index the new copy") }
        print("PASS: Custom filename, widescreen crop and trimmed copy")
        try recorder.renameRecording(first, to: "Meeting")
        guard let original = recorder.recentRecordings.matching("meeting").first?.url,
            recorder.lastRecording == copy, original.lastPathComponent == "Meeting.mp4"
        else { throw Failure("Renaming history changed the latest take") }
        let details = await RecordingDetails.load(original)
        guard details.thumbnail != nil, details.resolution == size.dimensions,
            let duration = details.duration, duration > 3, (details.bytes ?? 0) > 0
        else { throw Failure("Missing details for the renamed original") }
        print("PASS: Renamed an older take, loaded its thumbnail and preserved the latest copy")
    }

    static func checkMovie(size: CaptureGeometry, seconds: Double) async throws {
        guard let file = recorder.lastRecording, recorder.issue == nil else {
            throw Failure(recorder.issue ?? "No file saved")
        }
        let asset = AVURLAsset(url: file)
        let duration = try await asset.load(.duration).seconds
        let audio = try await asset.loadTracks(withMediaType: .audio)
        let video = try await asset.loadTracks(withMediaType: .video).first
        let pixels = try await video?.load(.naturalSize)
        print("\(file.lastPathComponent) · \(duration)s · \(size.width) × \(size.height)")
        guard audio.isEmpty, pixels == CGSize(width: size.width, height: size.height),
            abs(duration - seconds) < 0.35
        else { throw Failure("Expected silent cropped video lasting \(seconds)s") }
        let generator = AVAssetImageGenerator(asset: asset)
        let time = CMTime(seconds: duration - 0.2, preferredTimescale: 600)
        let frame = try await generator.image(at: time)
        try checkPattern(frame.image)
    }

    static func checkPattern(_ image: CGImage) throws {
        let bitmap = NSBitmapImageRep(cgImage: image)
        // Both the blue background and white bar have a strong blue channel.
        // A black frame or the red outline outside the crop does not.
        for x in [0, image.width / 2, image.width - 1] {
            for y in [0, image.height / 2, image.height - 1] {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                    color.blueComponent > 0.5
                else {
                    throw Failure(
                        "Unexpected test pattern at (\(x), \(y)). Check crop and final frame.")
                }
            }
        }
    }
}
