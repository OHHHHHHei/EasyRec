import ScreenCaptureKit

extension RecorderPreferences {
    func recordingConfiguration(
        size: CaptureGeometry, region: CGRect?, muted: Bool, sessionDeviceID: String? = nil
    ) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        if let region { configuration.sourceRect = region }
        configuration.width = size.width
        configuration.height = size.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: Int32(framesPerSecond))
        configuration.queueDepth = 5
        configuration.showsCursor = showsCursor
        if showMouseClicks {
            // ScreenCaptureKit renders click rings only in BGRA, independently of the cursor.
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showMouseClicks = true
        }
        configuration.capturesAudio = systemAudio
        configuration.captureMicrophone = microphone && !muted
        let input = sessionDeviceID ?? microphoneDeviceID
        if configuration.captureMicrophone && !input.isEmpty {
            configuration.microphoneCaptureDeviceID = input
        }
        configuration.excludesCurrentProcessAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        return configuration
    }
}
