import AVFoundation
import SwiftUI

struct MicrophoneSettings: View {
    @ObservedObject var recorder: RecorderModel
    @StateObject private var monitor = MicrophoneMonitor()
    @ViewState private var testing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(
                localized("麦克风", "Microphone"), selection: $recorder.preferences.microphoneDeviceID
            ) {
                Text(localized("系统默认", "System Default")).tag("")
                ForEach(monitor.devices, id: \.uniqueID) { device in
                    Text(device.localizedName).tag(device.uniqueID)
                }
                if !recorder.preferences.microphoneDeviceID.isEmpty
                    && !monitor.devices.contains(where: {
                        $0.uniqueID == recorder.preferences.microphoneDeviceID
                    })
                {
                    Text(localized("已选设备未连接", "Selected device disconnected")).tag(
                        recorder.preferences.microphoneDeviceID)
                }
            }
            HStack {
                Button(testing ? localized("停止测试", "Stop Test") : localized("测试麦克风", "Test Mic")) {
                    testing.toggle()
                }
                ProgressView(value: monitor.level).tint(.green)
                    .accessibilityLabel(localized("麦克风输入音量", "Microphone input level"))
            }
            if let message = monitor.message {
                Text(message).font(.caption).foregroundStyle(.orange)
            }
            Text(
                localized(
                    "测试仅显示输入音量，不保存声音。", "The test displays input levels without saving audio.")
            )
            .font(.caption).foregroundStyle(.secondary)
        }
        .task { monitor.refreshDevices() }
        .task(id: testing) {
            guard testing else { return }
            await monitor.run(deviceID: recorder.preferences.microphoneDeviceID)
            if !Task.isCancelled { testing = false }
        }
        .onChange(of: recorder.preferences.microphoneDeviceID) { testing = false }
        .onChange(of: recorder.phase) { if recorder.phase != .idle { testing = false } }
        .onReceive(
            NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)
        ) { _ in monitor.refreshDevices() }
        .onReceive(
            NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification)
        ) { _ in monitor.refreshDevices() }
        .disabled(recorder.phase != .idle)
    }
}
