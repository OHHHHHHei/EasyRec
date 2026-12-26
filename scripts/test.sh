#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p build
swiftc Sources/EasyRec/App/AppLanguage.swift Sources/EasyRec/Capture/CaptureGeometry.swift \
    Sources/EasyRec/Capture/RecordingState.swift \
    Tests/CaptureGeometryChecks.swift -o build/capture-geometry-checks
build/capture-geometry-checks
swiftc Sources/EasyRec/App/AppLanguage.swift Sources/EasyRec/Capture/RecorderPreferences.swift \
    Sources/EasyRec/Capture/RecordingPreset.swift Sources/EasyRec/UI/RecordingOutline.swift \
    Tests/PreferencesChecks.swift -o build/preferences-checks
build/preferences-checks
swiftc Sources/EasyRec/App/AppLanguage.swift Sources/EasyRec/Capture/CaptureGeometry.swift \
    Sources/EasyRec/Capture/RecordingState.swift Sources/EasyRec/Capture/RegionSizing.swift \
    Sources/EasyRec/Capture/CaptureRegion.swift \
    Sources/EasyRec/Capture/RememberedRegions.swift \
    Tests/RegionChecks.swift -o build/region-checks
build/region-checks
swiftc Sources/EasyRec/App/AppLanguage.swift Sources/EasyRec/App/RecordingShortcut.swift \
    Tests/ShortcutChecks.swift -o build/shortcut-checks
build/shortcut-checks
swiftc Sources/EasyRec/App/AppLanguage.swift Sources/EasyRec/Capture/CaptureGeometry.swift \
    Sources/EasyRec/Capture/RecordingState.swift \
    Sources/EasyRec/Capture/PreviewFrame.swift \
    Sources/EasyRec/Capture/RecorderPreferences.swift \
    Sources/EasyRec/Capture/RecordingConfiguration.swift \
    Tests/ConfigurationChecks.swift -o build/configuration-checks
build/configuration-checks
swiftc Sources/EasyRec/App/AppLanguage.swift Sources/EasyRec/Capture/RecordingFile.swift \
    Tests/RecordingFileChecks.swift -o build/recording-file-checks
build/recording-file-checks
swiftc Sources/EasyRec/Capture/RecentRecordings.swift Sources/EasyRec/Capture/RecordingAudioMeter.swift \
    Tests/WorkflowChecks.swift -o build/workflow-checks
build/workflow-checks
swiftc Sources/EasyRec/App/AppLanguage.swift Sources/EasyRec/Capture/RecorderPreferences.swift \
    Sources/EasyRec/Capture/RecordingHealth.swift Tests/RecordingHealthChecks.swift \
    -o build/recording-health-checks
build/recording-health-checks
swiftc Sources/EasyRec/App/ReleaseInfo.swift Tests/ReleaseInfoChecks.swift -o build/release-info-checks
build/release-info-checks
