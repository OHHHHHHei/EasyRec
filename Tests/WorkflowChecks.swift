import AVFoundation
import Foundation

@main
struct WorkflowChecks {
    @MainActor static func main() throws {
        let suite = "EasyRec.WorkflowChecks.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }

        let history = RecentRecordings(defaults: store)
        let files = (0...10).map { root.appendingPathComponent("\($0).mp4") }
        for (index, file) in files.enumerated() {
            try Data([UInt8(index)]).write(to: file)
            history.add(file, duration: Double(index))
        }
        precondition(history.entries.map(\.url) == Array(files.dropFirst().reversed()))
        history.add(files[4], duration: 12)
        precondition(history.entries.count == 10 && history.entries.first?.url == files[4])
        let renamed = root.appendingPathComponent("renamed.mp4")
        try FileManager.default.moveItem(at: files[4], to: renamed)
        history.renamed(files[4], to: renamed)
        let reloaded = RecentRecordings(defaults: store)
        precondition(reloaded.entries.first?.url == renamed)
        precondition(reloaded.entries.first?.duration == 12)
        precondition(reloaded.matching("  RENAMED ").map(\.url) == [renamed])
        precondition(reloaded.matching(" ").count == 10 && reloaded.matching("missing").isEmpty)
        precondition(reloaded.entries.first?.timeLabel == "0:12")
        let edited = root.appendingPathComponent("演示.mp4")
        try FileManager.default.moveItem(at: files[3], to: edited)
        reloaded.renamed(files[3], to: edited)
        precondition(reloaded.entries.first?.url == renamed)
        precondition(reloaded.matching("演示").first?.duration == 3)
        precondition(RecentRecordings.Entry(url: edited, duration: 3667).timeLabel == "1:01:07")
        print("PASS: Filename search, duration labels and renaming older history entries")
        reloaded.remove(files[1])
        precondition(reloaded.entries.count == 9)
        reloaded.add(files[8], duration: .nan)
        precondition(reloaded.entries.first?.duration == nil)
        reloaded.clear()
        precondition(RecentRecordings(defaults: store).entries.isEmpty)
        let retained = try FileManager.default.contentsOfDirectory(atPath: root.path)
        precondition(retained.count == 11)
        print(
            "PASS: Recent recordings survive relaunch, deduplicate, rename and clear without deleting media"
        )

        let mic = RecordingAudioMeter()
        let system = RecordingAudioMeter()
        let sound = try sample(.pcmFormatFloat32, interleaved: false)
        mic.observe(sound, at: 1)
        precondition(mic.level(at: 1) > 0.85)
        precondition(system.level(at: 1) == 0)
        system.observe(try sample(.pcmFormatInt16, interleaved: true), at: 1.1)
        precondition(system.level(at: 1.1) > 0.85)
        precondition(mic.level(at: 1.1) < mic.level(at: 1))
        precondition(mic.level(at: 1.5) == 0)
        system.observe(try sample(.pcmFormatInt32, interleaved: false), at: 2)
        precondition(system.level(at: 2) > 0.85)
        system.observe(try sample(.pcmFormatFloat32, interleaved: true, silent: true), at: 3)
        precondition(system.level(at: 3) == 0)
        print("PASS: Separate audio meters detect PCM peaks on either channel and decay to silence")
    }

    static func sample(
        _ kind: AVAudioCommonFormat, interleaved: Bool, silent: Bool = false
    ) throws -> CMSampleBuffer {
        let format = AVAudioFormat(
            commonFormat: kind, sampleRate: 48000, channels: 2, interleaved: interleaved)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32)!
        buffer.frameLength = 32
        for plane in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
            memset(plane.mData!, 0, Int(plane.mDataByteSize))
        }
        if !silent {
            // Feed only the right channel.
            let channel = interleaved ? 0 : 1
            let index = interleaved ? 1 : 0
            buffer.floatChannelData?[channel][index] = -0.5
            buffer.int16ChannelData?[channel][index] = -16384
            buffer.int32ChannelData?[channel][index] = -1_073_741_824
        }
        var sample: CMSampleBuffer?
        let status = CMAudioSampleBufferCreateWithPacketDescriptions(
            allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil,
            refcon: nil, formatDescription: format.formatDescription, sampleCount: 32,
            presentationTimeStamp: .zero, packetDescriptions: nil, sampleBufferOut: &sample)
        precondition(status == noErr)
        let result = sample!
        try result.setDataBuffer(fromAudioBufferList: buffer.audioBufferList)
        return result
    }
}
