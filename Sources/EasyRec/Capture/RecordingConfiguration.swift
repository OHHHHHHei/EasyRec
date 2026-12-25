import ScreenCaptureKit

extension RecorderPreferences {
    func recordingConfiguration(size: CaptureGeometry, region: CGRect?, muted: Bool)
        -> SCStreamConfiguration
    {
        let configuration = SCStreamConfiguration()
        if let region { configuration.sourceRect = region }
        configuration.width = size.width
        configuration.height = size.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: Int32(framesPerSecond))
        configuration.queueDepth = 5
        configuration.showsCursor = showsCursor
        configuration.capturesAudio = systemAudio
        configuration.captureMicrophone = microphone && !muted
        if configuration.captureMicrophone && !microphoneDeviceID.isEmpty {
            configuration.microphoneCaptureDeviceID = microphoneDeviceID
        }
        configuration.excludesCurrentProcessAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        return configuration
    }
}
