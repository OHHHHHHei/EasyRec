import ScreenCaptureKit

@main
struct ConfigurationChecks {
    static func main() throws {
        let region = CGRect(x: 50, y: 20, width: 650, height: 417)
        let size = try CaptureGeometry.fit(width: region.width, height: region.height, scale: 2)
        precondition(size == CaptureGeometry(width: 1300, height: 834))
        let config = PreviewFrame.configuration(size: size, region: region, showsCursor: false)
        precondition(config.sourceRect == region && !config.showsCursor)
        precondition(config.width == 522 && config.height == 336)
        precondition(!config.capturesAudio && !config.captureMicrophone)

        // Feed the same conversion used by SCStream without opening a display or a microphone.
        var buffer: CVPixelBuffer?
        let result = CVPixelBufferCreate(
            nil, config.width, config.height, kCVPixelFormatType_32BGRA, nil, &buffer)
        precondition(result == kCVReturnSuccess)
        guard let buffer else { fatalError("Missing test buffer") }
        CVPixelBufferLockBaseAddress(buffer, [])
        memset(CVPixelBufferGetBaseAddress(buffer), 0xff, CVPixelBufferGetDataSize(buffer))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        let frame = PreviewFrame.image(from: buffer)
        precondition(frame?.width == config.width && frame?.height == config.height)

        let small = PreviewFrame.configuration(
            size: CaptureGeometry(width: 160, height: 90), region: nil, showsCursor: true)
        precondition(small.width == 160 && small.height == 90 && small.showsCursor)
        let suite = "EasyRec.ConfigurationChecks.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        var preferences = RecorderPreferences(defaults: store)
        for fps in [30, 60] {
            preferences.framesPerSecond = fps
            let stream = preferences.recordingConfiguration(size: size, region: nil, muted: false)
            precondition(stream.minimumFrameInterval == CMTime(value: 1, timescale: Int32(fps)))
        }
        print("PASS: The stream uses the selected 30 or 60 fps interval")
        let ordinary = preferences.recordingConfiguration(size: size, region: nil, muted: false)
        precondition(!ordinary.showMouseClicks && ordinary.showsCursor)
        preferences.showsCursor = false
        preferences.showMouseClicks = true
        let highlighted = preferences.recordingConfiguration(size: size, region: nil, muted: false)
        precondition(highlighted.showMouseClicks && !highlighted.showsCursor)
        precondition(highlighted.pixelFormat == kCVPixelFormatType_32BGRA)
        for preset in RecorderPreferences.Quality.allCases {
            let wide = try CaptureGeometry.fit(
                width: 3840, height: 2160, scale: 2, maxEdge: Double(preset.rawValue))
            precondition(wide.width == preset.rawValue && wide.height == preset.rawValue * 9 / 16)
            let small = try CaptureGeometry.fit(
                width: 160, height: 90, scale: 2, maxEdge: Double(preset.rawValue))
            precondition(small.width == 320 && small.height == 180)
        }
        print("PASS: All quality limits preserve aspect and avoid upscaling")
        preferences.microphone = true
        preferences.microphoneDeviceID = ""
        let pinned = preferences.recordingConfiguration(
            size: size, region: region, muted: false, sessionDeviceID: "headset")
        precondition(pinned.microphoneCaptureDeviceID == "headset")
        let disconnected = preferences.recordingConfiguration(
            size: size, region: region, muted: true, sessionDeviceID: "headset")
        precondition(!disconnected.captureMicrophone && disconnected.microphoneCaptureDeviceID == nil)
        precondition(preferences.microphoneDeviceID.isEmpty)
        print("PASS: The default mic is pinned for a take without changing the saved preference")
        preferences.microphoneDeviceID = "test-input"
        for systemAudio in [true, false] {
            preferences.systemAudio = systemAudio
            for microphone in [true, false] {
                preferences.microphone = microphone
                for muted in [false, true, false] {
                    let segment = preferences.recordingConfiguration(
                        size: size, region: region, muted: muted)
                    precondition(segment.capturesAudio == systemAudio)
                    precondition(segment.captureMicrophone == (microphone && !muted))
                    if segment.captureMicrophone {
                        precondition(segment.microphoneCaptureDeviceID == "test-input")
                    }
                    precondition(segment.sourceRect == config.sourceRect)
                    precondition(segment.showMouseClicks && !segment.showsCursor)
                    precondition(segment.width == 1300 && segment.height == 834)
                }
            }
        }
        print(
            "PASS: Click highlighting is opt-in and independent of cursor visibility across segments"
        )
        print("PASS: Mute and restore preserve system sound, microphone selection and crop")
        print("PASS: Preview crop, Retina scaling, silent configuration and frame conversion")
    }
}
