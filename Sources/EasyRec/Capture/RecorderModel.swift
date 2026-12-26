import AVFoundation
import AppKit
import ColorSync
import ScreenCaptureKit

/// UI and lifecycle changes run on the main actor. System delegate callbacks
/// hop here and check object identity so a previous session cannot reset a new one.
@MainActor
final class RecorderModel: NSObject, ObservableObject {
    static let shared = RecorderModel()

    @Published private(set) var phase = RecordingPhase.idle {
        didSet {
            switch phase {
            case .recording, .paused:
                if #available(macOS 15.2, *), preferences.showsRegionOutline, let region,
                    let screen = filter?.selectedScreen
                {
                    outline.show(region: region, on: screen, paused: phase == .paused)
                }
            case .idle, .finishing: outline.hide()
            default: break
            }
        }
    }
    private let outline = RecordingOutline()
    @Published var savedPresets = SavedPresets()
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var fileBytes = 0
    @Published private(set) var lastRecording: URL?
    let recentRecordings = RecentRecordings()
    @Published private(set) var systemMeter: RecordingAudioMeter?
    @Published private(set) var micMeter: RecordingAudioMeter?
    private var lastTarget:
        (filter: SCContentFilter, region: CGRect?, pickerActive: Bool, name: String)?
    @Published private(set) var outputDirectory: URL
    @Published var issue: String?
    @Published var preferences = RecorderPreferences() {
        didSet {
            preferences.save()
            AppLanguage.current = preferences.language
        }
    }
    @Published private(set) var countdownRemaining = 0
    @Published private var sessionMicrophone: RecordingMicrophone?
    var isMicrophoneMuted: Bool { sessionMicrophone?.isMuted == true }
    var microphoneNotice: RecordingMicrophone.Notice? { sessionMicrophone?.notice }
    private var countdownTask: Task<Void, Error>?

    @Published private(set) var filter: SCContentFilter?
    @Published private(set) var region: CGRect?
    @Published private var rememberedRegions = RememberedRegions()
    var rememberRegions: Bool {
        get { rememberedRegions.enabled }
        set { rememberedRegions.enabled = newValue }
    }
    private let regionSelector = RegionSelectionController()
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var segmentURL: URL?
    private var segments: RecordingSegments?
    @Published private(set) var space: RecordingSpace?
    @Published private(set) var recoveries = PendingRecording.load() {
        didSet { PendingRecording.save(recoveries) }
    }
    @Published private(set) var recoveryDirectory: URL?
    @Published private(set) var exportProgress: Double?
    private var failedExport: RecordingSegments?
    private var progressTask: Task<Void, Never>?
    private var activeTime = RecordingTimer()
    private var interruption: String?
    private var failedRecordingIssue: String?
    private static let outputDirectoryKey = "recordingOutputDirectory"

    override private init() {
        if let savedPath = UserDefaults.standard.string(forKey: Self.outputDirectoryKey) {
            outputDirectory = URL(fileURLWithPath: savedPath, isDirectory: true)
        } else {
            let movies =
                FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                    "Movies", isDirectory: true)
            outputDirectory = movies.appendingPathComponent("EasyRec", isDirectory: true)
        }
        super.init()
        SCContentSharingPicker.shared.add(self)
        for event in [
            AVCaptureDevice.wasDisconnectedNotification, AVCaptureDevice.wasConnectedNotification,
        ] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(inputChanged(_:)), name: event, object: nil)
        }
    }

    var canStart: Bool { phase == .idle && filter != nil }
    var canRecordAgain: Bool {
        phase == .idle && filter == nil && lastTarget != nil && !canRetryExport
    }
    var recordAgainTitle: String {
        guard let target = lastTarget else { return localized("再录", "Record Again") }
        return localized("再次录制 · \(target.name)", "Record Again · \(target.name)")
    }
    var canStop: Bool { phase == .recording || phase == .paused || phase == .stopFailed }
    var canPause: Bool { phase == .recording || phase == .paused }
    var canRetryExport: Bool { phase == .idle && failedExport != nil }
    var savingStatus: String {
        guard let exportProgress else { return localized("正在保存…", "Saving…") }
        return localized(
            "正在合成 · \(Int(exportProgress * 100))%", "Exporting · \(Int(exportProgress * 100))%")
    }
    var canToggleMicrophone: Bool {
        sessionMicrophone != nil && canPause && microphoneNotice != .disconnected
    }
    var recordingEstimate: RecordingEstimate? {
        guard canPause, let space else { return nil }
        return RecordingEstimate(
            elapsed: duration, written: fileBytes, free: space.bytes,
            stopIn: preferences.remainingTime(after: duration))
    }
    var selectedTarget: CaptureTargetKind? {
        filter.map { region != nil ? .region : $0.style == .display ? .display : .window }
    }
    var durationSummary: String {
        guard preferences.stopAfterMinutes > 0 else { return formattedDuration }
        return formattedDuration + " / " + Self.timeString(preferences.stopAfterMinutes * 60)
    }

    var formattedDuration: String { Self.timeString(Int(max(0, duration))) }

    private static func timeString(_ seconds: Int) -> String {
        return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
    }

    func chooseContent(_ target: CaptureTargetKind) {
        guard phase == .idle else { return }
        issue = nil
        if target == .region {
            guard #available(macOS 15.2, *) else {
                issue = localized(
                    "区域录制需要 macOS 15.2 或更新版本。", "Region recording requires macOS 15.2 or later.")
                return
            }
        }
        phase = target == .region ? .choosingRegion : .choosing
        let picker = SCContentSharingPicker.shared
        var configuration = SCContentSharingPickerConfiguration()
        switch target {
        case .display, .region: configuration.allowedPickerModes = [.singleDisplay]
        case .window: configuration.allowedPickerModes = [.singleWindow]
        }
        configuration.allowsChangingSelectedContent = false
        configuration.excludedBundleIDs = Bundle.main.bundleIdentifier.map { [$0] } ?? []
        picker.defaultConfiguration = configuration
        picker.maximumStreamCount = 1
        picker.isActive = true
        picker.present()
    }

    func editRegion() {
        guard canStart, let filter, let region else { return }
        issue = nil
        phase = .choosingRegion
        selectRegion(in: filter, initial: region)
    }

    private func selectRegion(in filter: SCContentFilter, initial: CGRect? = nil) {
        guard #available(macOS 15.2, *), let screen = filter.selectedScreen else {
            phase = .idle
            issue = localized(
                "所选显示器已不可用，请重新选择。", "This display is no longer available. Choose another display.")
            RecorderWindowController.shared.show()
            return
        }
        let displayKey = filter.includedDisplays.first.flatMap {
            CGDisplayCreateUUIDFromDisplayID($0.displayID)?.takeRetainedValue()
        }.map { CFUUIDCreateString(nil, $0) as String }
        let proposed = initial ?? rememberedRegions.region(for: displayKey, in: screen.frame.size)
        RecorderWindowController.shared.hide()
        regionSelector.present(
            on: screen, initial: proposed, display: displayKey,
            scale: Double(filter.pointPixelScale), maxEdge: preferences.quality.rawValue
        ) { [weak self] rect in
            guard let self else { return }
            self.filter = filter
            region = rect
            rememberedRegions.save(rect, for: displayKey)
            phase = .idle
            RecorderWindowController.shared.show()
        } onCancel: { [weak self] in
            self?.cancelContentSelection()
        }
    }

    func cancelContentSelection() {
        guard phase == .choosing || phase == .choosingRegion else { return }
        regionSelector.dismiss()
        // Until a replacement is confirmed, the existing selection is still the user's target.
        if filter == nil { SCContentSharingPicker.shared.isActive = false }
        phase = .idle
        RecorderWindowController.shared.show()
    }

    func chooseOutputDirectory(in window: NSWindow?) async {
        guard phase == .idle else { return }
        issue = nil
        phase = .choosingDestination
        defer { if phase == .choosingDestination { phase = .idle } }

        let panel = NSOpenPanel()
        panel.title = localized("选择录制保存文件夹", "Choose a recording folder")
        panel.prompt = localized("保存到这里", "Save Here")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL =
            FileManager.default.fileExists(atPath: outputDirectory.path)
            ? outputDirectory : outputDirectory.deletingLastPathComponent()
        let response: NSApplication.ModalResponse
        if let window {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = await panel.begin()
        }
        guard response == .OK, let url = panel.url else { return }
        outputDirectory = url.standardizedFileURL
        UserDefaults.standard.set(outputDirectory.path, forKey: Self.outputDirectoryKey)
        await refreshSpace()
    }

    func refreshSpace() async {
        let directory = outputDirectory
        let latest = await RecordingSpace.read(in: directory)
        if directory == outputDirectory, latest != space { space = latest }
    }

    func openOutputDirectory() {
        do {
            try FileManager.default.createDirectory(
                at: outputDirectory, withIntermediateDirectories: true)
            NSWorkspace.shared.open(outputDirectory)
        } catch {
            issue = localized(
                "无法打开保存文件夹：\(error.localizedDescription)",
                "Could not open the folder. \(error.localizedDescription)")
        }
    }

    private func nextRecordingURL() -> URL {
        let filename = preferences.naming.filename(at: Date())
        return RecordingSegments.availableDestination(
            outputDirectory.appendingPathComponent(filename), reservingSegments: true)
    }

    func recordAgain() async {
        guard canRecordAgain, let target = lastTarget else { return }
        if target.pickerActive { SCContentSharingPicker.shared.isActive = true }
        filter = target.filter
        region = target.region
        await start()
        if phase == .idle {
            // A cancelled countdown leaves the previous file and its actions available.
            // If macOS rejected the retained target, let the user choose a fresh one.
            if lastTarget == nil, let issue {
                self.issue =
                    localized(
                        "请重新选择录制目标。\n", "Choose the recording source again.\n") + issue
            }
            SCContentSharingPicker.shared.isActive = false
            filter = nil
            region = nil
        }
    }

    func toggleRecording() async {
        if phase == .countdown {
            cancelCountdown()
        } else if canStop {
            await stop()
        } else if canStart {
            await start()
        } else if canRecordAgain {
            await recordAgain()
        } else if phase == .idle {
            RecorderWindowController.shared.show()
        }
    }

    func cancelCountdown() {
        guard phase == .countdown else { return }
        countdownTask?.cancel()
        countdownTask = nil
        countdownRemaining = 0
        phase = .idle
    }

    func cancelPreparation() {
        if phase == .countdown {
            cancelCountdown()
        } else {
            cancelContentSelection()
        }
    }

    func start() async {
        guard canStart else { return }
        issue = nil
        phase = .starting
        do {
            try FileManager.default.createDirectory(
                at: outputDirectory, withIntermediateDirectories: true)

            await refreshSpace()
            var microphone: RecordingMicrophone?
            if preferences.microphone {
                if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                    phase = .requestingMicrophone
                }
                let allowed = await AVCaptureDevice.requestAccess(for: .audio)
                phase = .starting
                guard allowed else { throw CaptureError.microphoneDenied }
                guard let device = MicrophoneMonitor.device(id: preferences.microphoneDeviceID),
                    device.isConnected
                else { throw CaptureError.microphoneUnavailable }
                microphone = RecordingMicrophone(deviceID: device.uniqueID)
            }
            if preferences.countdownSeconds > 0 {
                phase = .countdown
                countdownRemaining = preferences.countdownSeconds
                let task = Task { @MainActor in
                    while countdownRemaining > 0 {
                        try await Task.sleep(for: .seconds(1))
                        countdownRemaining -= 1
                    }
                }
                countdownTask = task
                do { try await task.value } catch { return }
                guard !task.isCancelled else { return }
                countdownTask = nil
                phase = .starting
            }
            let item = PendingRecording(
                destination: nextRecordingURL(), framesPerSecond: preferences.framesPerSecond)
            segments = try RecordingSegments(
                destination: item.destination, framesPerSecond: item.framesPerSecond)
            sessionMicrophone = microphone
            recoveries = [item] + recoveries.filter { $0.id != item.id }
            lastTarget = nil
            lastRecording = nil
            recoveryDirectory = nil
            failedExport = nil
            interruption = nil
            activeTime = RecordingTimer()
            duration = 0
            fileBytes = 0
            if preferences.autoHideToolbar {
                RecorderWindowController.shared.hideForRecording()
            }
            await startSegment()
        } catch {
            issue = localized(
                "启动失败：\(error.localizedDescription)",
                "Could not start recording. \(error.localizedDescription)")
            phase = .idle
        }
    }

    private func startSegment() async {
        guard let filter, let segments else { return }
        let switchingMicrophone = phase == .switchingMicrophone
        if !switchingMicrophone { phase = .starting }
        var startingStream: SCStream?
        do {
            if let mic = sessionMicrophone, !mic.isMuted,
                MicrophoneMonitor.device(id: mic.deviceID)?.isConnected != true
            {
                guard !segments.files.isEmpty else { throw CaptureError.microphoneUnavailable }
                await microphoneConnectionChanged(id: mic.deviceID, connected: false)
            }
            guard let size = targetPixelSize else { throw CaptureError.invalidSize }
            let configuration = preferences.recordingConfiguration(
                size: size, region: region, muted: isMicrophoneMuted,
                sessionDeviceID: sessionMicrophone?.deviceID)

            let recordingConfiguration = SCRecordingOutputConfiguration()
            recordingConfiguration.outputURL = segments.nextURL
            recordingConfiguration.outputFileType = .mp4
            recordingConfiguration.videoCodecType = .h264
            let recordingOutput = SCRecordingOutput(
                configuration: recordingConfiguration, delegate: self)
            let captureStream = SCStream(
                filter: filter, configuration: configuration, delegate: self)
            // Attach before startCapture so the first captured frame reaches the file.
            try captureStream.addRecordingOutput(recordingOutput)
            if configuration.capturesAudio {
                systemMeter = RecordingAudioMeter.attach(to: captureStream, type: .audio)
            }
            if configuration.captureMicrophone {
                micMeter = RecordingAudioMeter.attach(to: captureStream, type: .microphone)
            }
            self.stream = captureStream
            startingStream = captureStream
            self.output = recordingOutput
            segmentURL = segments.nextURL
            try await captureStream.startCapture()
        } catch {
            if let startingStream, stream !== startingStream { return }
            let action =
                switchingMicrophone
                ? localized("切换麦克风后无法继续录制", "Could not resume after switching the microphone")
                : localized("启动失败", "Could not start recording")
            await finishFailedCapture(message: "\(action) · \(error.localizedDescription)")
        }
    }

    @objc private nonisolated func inputChanged(_ notification: Notification) {
        guard let device = notification.object as? AVCaptureDevice else { return }
        let id = device.uniqueID
        let connected = notification.name == AVCaptureDevice.wasConnectedNotification
        Task { @MainActor [weak self] in
            await self?.microphoneConnectionChanged(id: id, connected: connected)
        }
    }

    func microphoneConnectionChanged(id: String, connected: Bool) async {
        guard sessionMicrophone?.deviceID == id else { return }
        let wasEnabled = sessionMicrophone?.connectionChanged(id: id, connected: connected)
        if wasEnabled == true && phase == .recording {
            await stopSegment(for: .switchingMicrophone)
        }
    }

    func toggleMicrophoneMute() async {
        guard canToggleMicrophone, let mic = sessionMicrophone else { return }
        if mic.isMuted && MicrophoneMonitor.device(id: mic.deviceID)?.isConnected != true {
            await microphoneConnectionChanged(id: mic.deviceID, connected: false)
            return
        }
        issue = nil
        sessionMicrophone?.toggleMute()
        if phase == .recording {
            // SCStream.updateConfiguration ends an attached SCRecordingOutput.
            // Close this segment first, then resume with the new microphone state.
            await stopSegment(for: .switchingMicrophone)
            if phase == .stopFailed { sessionMicrophone = mic }
        }
    }

    func togglePause() async {
        if phase == .paused {
            issue = nil
            await startSegment()
        } else if phase == .recording {
            await stopSegment(for: .pausing)
        }
    }

    func stop() async {
        guard canStop else { return }
        if phase == .paused {
            await finishRecording()
            return
        }
        if let failure = failedRecordingIssue {
            await finishFailedCapture(message: failure)
            return
        }
        await stopSegment(for: .finishing)
    }

    private func stopSegment(for transition: RecordingPhase) async {
        guard let stream else { return }
        phase = transition
        do {
            try await stream.stopCapture()
            // The finish callback closes this segment before pause or final export.
        } catch {
            guard self.stream === stream else { return }
            phase = .stopFailed
            let action =
                transition == .switchingMicrophone
                ? localized("麦克风未切换，请重试停止", "Microphone unchanged. Try stopping again")
                : localized("停止请求失败，请重试", "Could not stop. Try again")
            issue = "\(action) · \(error.localizedDescription)"
        }
    }

    private func finishRecording() async {
        guard let segments else { return }
        await save(segments, to: segments.destination)
        if interruption == nil, let filter {
            lastTarget = (filter, region, SCContentSharingPicker.shared.isActive, targetName)
        }
        clearSession()
        SCContentSharingPicker.shared.isActive = false
        filter = nil
        region = nil
    }

    func forgetRecovery(_ item: PendingRecording) {
        recoveries.removeAll { $0.id == item.id }
        if failedExport?.destination == item.destination { failedExport = nil }
        if recoveryDirectory == item.directory { recoveryDirectory = nil }
    }

    func recover(_ item: PendingRecording) async {
        guard phase == .idle else { return }
        phase = .finishing
        defer { phase = .idle }
        interruption = nil
        recoveryDirectory = item.directory
        failedExport = nil
        issue = nil
        do {
            let parts = try await item.loadSegments()
            guard !parts.files.isEmpty else {
                issue = localized(
                    "未找到可用的视频片段。原文件已保留。", "No readable video segments. Files kept in place.")
                return
            }
            try FileManager.default.createDirectory(
                at: outputDirectory, withIntermediateDirectories: true)
            let proposed = outputDirectory.appendingPathComponent(
                item.destination.lastPathComponent)
            await save(parts, to: RecordingSegments.availableDestination(proposed))
        } catch {
            issue =
                localized("无法恢复录制：", "Could not recover recording. ") + error.localizedDescription
        }
    }

    func retryExport() async {
        guard phase == .idle, let failedExport else { return }
        let proposed = outputDirectory.appendingPathComponent(
            failedExport.destination.lastPathComponent)
        await save(failedExport, to: RecordingSegments.availableDestination(proposed))
        phase = .idle
    }

    private func save(_ segments: RecordingSegments, to destination: URL) async {
        phase = .finishing
        issue = nil
        do {
            let file = try await segments.save(to: destination) { self.exportProgress = $0 }
            await rememberRecording(file)
            recoveries.removeAll { $0.destination == segments.destination }
            failedExport = nil
            recoveryDirectory = nil
            issue = interruption.map {
                localized(
                    "录制已中断，已保存结束前的内容：\($0)",
                    "Recording interrupted. Saved the available footage. \($0)")
            }
            if segments.skippedParts > 0 {
                recoveryDirectory = segments.directory
                issue = localized(
                    "已恢复可用内容。另有 \(segments.skippedParts) 个无法读取的片段保留在原文件夹。",
                    "Recovered the readable footage. Kept \(segments.skippedParts) unreadable parts in the original folder."
                )
            }
        } catch {
            failedExport = segments
            recoveryDirectory = segments.directory
            issue =
                localized(
                    "保存失败：\(error.localizedDescription)\n可在设置中更换保存位置后重试。\n片段保留在：\(segments.directory.path)",
                    "Save failed. \(error.localizedDescription)\nChoose another folder in Settings and retry.\nSegments saved in \(segments.directory.path)"
                )
        }
        exportProgress = nil
    }

    func revealRecovery() {
        if let recoveryDirectory { NSWorkspace.shared.open(recoveryDirectory) }
    }

    private func rememberRecording(_ file: URL) async {
        lastRecording = file
        let seconds = try? await AVURLAsset(url: file).load(.duration).seconds
        recentRecordings.add(file, duration: seconds)
    }

    func trimRecording(_ source: URL, from start: Double, to end: Double) async {
        guard phase == .idle else { return }
        phase = .finishing
        issue = nil
        defer {
            exportProgress = nil
            phase = .idle
        }
        do {
            let copy = try await RecordingSegments.trim(source, from: start, to: end) {
                self.exportProgress = $0
            }
            await rememberRecording(copy)
        } catch {
            issue = localized(
                "裁剪失败：\(error.localizedDescription)",
                "Could not trim video. \(error.localizedDescription)")
        }
    }

    func renameRecording(_ file: URL? = nil, to name: String) throws {
        guard let source = file ?? lastRecording else { return }
        let renamed = try RecordingFile.rename(source, to: name)
        if lastRecording == source { lastRecording = renamed }
        recentRecordings.renamed(source, to: renamed)
    }

    private func existingRecording(_ file: URL?) -> URL? {
        guard let file = file ?? lastRecording else { return nil }
        guard FileManager.default.fileExists(atPath: file.path) else {
            recentRecordings.remove(file)
            if lastRecording == file { lastRecording = nil }
            issue = localized("找不到录制文件。", "Recording file not found.")
            return nil
        }
        return file
    }

    @discardableResult
    func copyRecording(_ file: URL? = nil) -> Bool {
        guard let url = existingRecording(file) else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.writeObjects([url as NSURL])
    }

    func revealRecording(_ file: URL? = nil) {
        guard let url = existingRecording(file) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func playRecording(_ file: URL? = nil) {
        guard let url = existingRecording(file) else { return }
        NSWorkspace.shared.open(url)
    }

    private func clearCapture() {
        progressTask?.cancel()
        progressTask = nil
        output = nil
        stream = nil
        systemMeter = nil
        micMeter = nil
        segmentURL = nil
    }

    private func clearSession() {
        RecorderWindowController.shared.restoreAfterRecording()
        clearCapture()
        segments = nil
        sessionMicrophone = nil
        failedRecordingIssue = nil
        phase = .idle
    }

    private func preserveFailedSession() {
        if let segments {
            if rmdir(segments.directory.path) == 0 {
                recoveries.removeAll { $0.destination == segments.destination }
                clearSession()
                return
            }
            recoveryDirectory = segments.directory
            issue =
                (issue ?? localized("录制失败", "Recording failed"))
                + localized(
                    "\n片段保留在：\(segments.directory.path)",
                    "\nSegments saved in \(segments.directory.path)")
        }
        clearSession()
    }

    /// Output failure does not imply that capture has stopped. Keep the stream
    /// and block a new recording until stop succeeds; expose retry on failure.
    private func finishFailedCapture(message: String) async {
        guard phase != .finishing || failedRecordingIssue == nil else { return }
        failedRecordingIssue = message
        progressTask?.cancel()
        phase = .finishing
        issue = message
        guard let failedStream = stream else {
            preserveFailedSession()
            return
        }
        do {
            try await failedStream.stopCapture()
        } catch let error as SCStreamError where error.code == .attemptToStopStreamState {
            // The system explicitly confirms that no running capture remains.
        } catch {
            guard stream === failedStream else { return }
            phase = .stopFailed
            issue = localized(
                "\(message)\n停止采集失败，请点击重试停止：\(error.localizedDescription)",
                "\(message)\nCould not stop capture. Try stopping again. \(error.localizedDescription)"
            )
            return
        }
        guard stream === failedStream else { return }
        preserveFailedSession()
    }
}

extension RecorderModel: SCContentSharingPickerObserver {
    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didCancelFor stream: SCStream?
    ) {
        Task { @MainActor [weak self] in
            self?.cancelContentSelection()
        }
    }

    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didUpdateWith filter: SCContentFilter, for stream: SCStream?
    ) {
        Task { @MainActor [weak self] in
            guard let self, phase == .choosing || phase == .choosingRegion else { return }
            if phase == .choosingRegion {
                selectRegion(in: filter)
                return
            }
            self.filter = filter
            region = nil
            phase = .idle
            RecorderWindowController.shared.show()
        }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor [weak self] in
            guard let self, phase == .choosing || phase == .choosingRegion else { return }
            phase = .idle
            issue = localized(
                "无法选择录制内容：\(error.localizedDescription)",
                "Could not select a source. \(error.localizedDescription)")
            RecorderWindowController.shared.show()
        }
    }
}

extension RecorderModel: SCRecordingOutputDelegate {
    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in
            guard let self, output === recordingOutput,
                phase == .starting || phase == .switchingMicrophone
            else { return }
            phase = .recording
            activeTime.resume(at: ProcessInfo.processInfo.systemUptime)
            progressTask = Task { @MainActor [weak self] in
                var nextSpaceCheck = ProcessInfo.processInfo.systemUptime + 10
                while !Task.isCancelled {
                    guard let self, let output else { return }
                    fileBytes = (segments?.bytes ?? 0) + output.recordedFileSize
                    // A static screen may deliver no new frames. Time the active session
                    // independently of the timestamp of the last encoded sample.
                    let elapsed = activeTime.elapsed(at: ProcessInfo.processInfo.systemUptime)
                    duration = elapsed
                    let remaining = preferences.remainingTime(after: elapsed)
                    if remaining == 0 && phase == .recording {
                        await stop()
                        return
                    }
                    if ProcessInfo.processInfo.systemUptime >= nextSpaceCheck {
                        nextSpaceCheck = ProcessInfo.processInfo.systemUptime + 10
                        Task { await self.refreshSpace() }
                    }
                    let delay = min(1, max(0.1, remaining ?? 1))
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                }
            }
        }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in
            guard let self, output === recordingOutput, failedRecordingIssue == nil else { return }
            guard let segmentURL, let segments else { return }
            segments.append(segmentURL, bytes: recordingOutput.recordedFileSize)
            activeTime.pause(at: ProcessInfo.processInfo.systemUptime)
            duration = activeTime.elapsed(at: ProcessInfo.processInfo.systemUptime)
            fileBytes = segments.bytes
            clearCapture()
            if preferences.remainingTime(after: duration) == 0 {
                await finishRecording()
                return
            }
            switch phase {
            case .pausing:
                phase = .paused
            case .switchingMicrophone:
                await startSegment()
            default:
                await finishRecording()
            }
        }
    }

    nonisolated func recordingOutput(
        _ recordingOutput: SCRecordingOutput, didFailWithError error: Error
    ) {
        Task { @MainActor [weak self] in
            guard let self, output === recordingOutput else { return }
            await finishFailedCapture(
                message: localized(
                    "保存失败：\(error.localizedDescription)。本次文件可能不完整，请重新录制。",
                    "Save failed. \(error.localizedDescription) The file may be incomplete. Try recording again."
                ))
        }
    }
}

extension RecorderModel: SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.stream === stream else { return }
            if let failure = failedRecordingIssue {
                issue = failure
                preserveFailedSession()
                return
            }
            interruption = error.localizedDescription
            phase = .finishing
        }
    }
}

#if EASYREC_CAPTURE_TEST
extension RecorderModel {
    func selectTestWindow(_ window: SCWindow, crop: CGRect) {
        filter = SCContentFilter(desktopIndependentWindow: window)
        region = crop
    }
}
#endif
