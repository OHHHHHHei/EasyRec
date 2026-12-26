# Architecture

EasyRec is a native macOS application built with SwiftUI, AppKit, and ScreenCaptureKit. The executable is a single Swift package target; the directories separate responsibilities rather than creating extra package dependencies.

## Source layout

| Directory | Responsibility |
| --- | --- |
| `Sources/EasyRec/App` | Application entry, menu bar, termination handling, and the floating window |
| `Sources/EasyRec/Capture` | Recording state, content selection, capture configuration, output lifecycle, and dimensions |
| `Sources/EasyRec/UI` | Toolbar, settings, reusable controls, and shared appearance |
| `Resources` | Bundle metadata, icon artwork, and ICNS |
| `scripts` | Local application packaging, icon conversion, and standalone checks |
| `Tests` | Geometry, preferences, shortcuts, preview, audio configuration and export checks |

`RecorderModel` owns the capture session. SwiftUI observes it, while `RecorderWindowController` owns the borderless AppKit panel. The window and SwiftUI background share their size and corner radius through `RecorderAppearance`.

## Recording flow

1. A toolbar action opens `SCContentSharingPicker` for one display or window.
2. The model retains the selected `SCContentFilter`. Region selection adds an editable, display-local crop. Reopening that crop reuses the filter and keeps the original rectangle until confirmation. The toolbar displays the target and output dimensions. On macOS versions before 15.2 it uses a generic target label.
   On request, `PreviewFrame` starts a silent screen stream with that filter and crop, converts one frame to a CGImage and stops. No recording output or file is created. The popover owns the image.
3. Record creates an `SCStreamConfiguration`, an `SCRecordingOutput`, and an `SCStream`.
4. `SCRecordingOutput` handles H.264 encoding and MP4 writing. Its start callback enables the recording state and progress updates.
5. Pause stops the current stream and waits for the output to finish its segment. Resume starts another stream using the same selection. An active microphone change also closes the segment because updating the stream configuration ends its recording output. The finish callback starts the next segment with the new mute state. A toggle while paused only changes the next segment. Muting leaves system sound and saved preferences intact.
6. Stop finishes the active segment, or saves directly from the paused state. `RecordingSegments` normally moves a single segment directly. If the MP4 edit list holds the final frame beyond the encoded samples, a passthrough export preserves that time without re-encoding.
7. Multi-segment exports exclude paused time and re-encode video across cuts. When audio continues more than one frame past the video, EasyRec holds the last picture over the remaining audio. For held frames, the compositor uses the selected frame interval and places a copy of the last visible picture at the end of the timeline. Other joins use source timing.
8. `AudioJoin` decodes one track at a time in small blocks and writes a continuous 48 kHz stereo Apple Lossless file per track beside the destination. This avoids the offline audio mix that could stall or introduce silence during repeated exports. At restart boundaries it mirrors up to 45 ms from the same take to fill a short gap, capped at 5% of the take across both edges. It leaves existing samples at their original speed, keeps missing tracks silent and preserves longer pauses. Audio preparation contributes the first 15% of export progress when audio is present. The temporary files are removed on success or failure.
9. The recorder persists each pending destination and frame rate in local defaults when it creates a session. Recovery reopens that directory, orders numbered parts, and exports only readable clips. Successful saves remove consumed segments and the pending entry. Unreadable or unrelated files remain on disk.

`RecorderPreferences` stores user options in UserDefaults. `RecordingShortcuts` registers configurable Carbon hotkeys without an event monitor. It reuses registrations when swapping actions and saves changes after the new combinations register successfully. `RegionSelectionController` draws a crop overlay on the display authorized by the system picker; `CaptureRegion` supplies screen-local point coordinates. `MicrophoneMonitor` uses a short-lived AVCaptureSession only while the input test is explicitly enabled.

`CaptureGeometry` converts the selected content's point dimensions and Retina scale to even pixel dimensions. The selected quality caps the longer edge at 3840, 1920 or 1280 pixels. Target summaries and stream configuration share those dimensions. ScreenCaptureKit draws click highlights on BGRA frames when enabled.

`RecordingTimer` sums active capture intervals using system uptime. It excludes countdown and pause intervals, including when the source is static. The duration limit triggers the same stop path as a manual stop. Auto-hide only restores a toolbar that EasyRec hid automatically.

`AppLanguage` selects the text shown in SwiftUI and AppKit. The app bundle contains English and Simplified Chinese microphone usage descriptions for macOS permission dialogs.

## State and callbacks

The normal session follows `idle → starting → countdown (optional) → starting → recording → finishing → idle`. Pause uses `recording → pausing → paused → starting → recording`. The menu bar uses the same recording duration as the toolbar. Waiting for microphone permission and switching the microphone have dedicated states. Content and folder selection have separate temporary states. A failed stop exposes a retry action and prevents a new recording from starting over an unresolved session.

The model is main-actor isolated. System delegates enter the main actor and compare the callback's stream or output identity with the current session. This prevents a delayed callback from clearing another session. Capture handles remain alive while the recording output finishes the file.

## Storage and permissions

Recordings are saved directly in the chosen directory, with timestamp-based names and a numeric suffix if a filename already exists. The chosen directory is stored in UserDefaults. Existing preferences and the bundle identity remain stable across this cleanup.

The macOS picker manages screen-sharing selection. Microphone permission is requested when recording with the microphone enabled or when testing the input level. The only network request is a user-initiated lookup of the latest GitHub release in General. `ReleaseInfo` compares the stable tag with the bundled version and links to the published installer if present. Downloads and installation are manual. The request includes no recording data.

## Appearance and compatibility

The deployment target is macOS 15. The toolbar uses the macOS 26 glass API when available, with an AppKit visual-effect fallback on earlier systems. A nearly white surface keeps the toolbar bright; the settings content has an explicit white background. Building therefore requires the macOS 26 SDK or newer even though the app can run on macOS 15.

### Recording presets and regions

`RecordingPreset` groups capture preferences. Both the menu bar and settings apply it through the same property. `RegionSizing` maps output pixels to screen points with the active display scale and quality limit. `SavedRegions` stores named rectangles independently of the last automatic selection. `RecordingOutline` draws click-through strips outside the confirmed crop during recording and pause.

### Local recording library

`RecordingLibrary` and the menu bar share the ten entries in `RecentRecordings`. Only URLs and durations are persisted. `RecordingDetails` reads size and video metadata and requests a small thumbnail on demand. Renaming an older recording preserves the active toolbar result. Trimming writes a separate file. Clearing history affects only the index.

### Recording status

`RecordingEstimate` divides the available recording budget by the average bytes per active second. It reserves room for existing segments and their final export, and caps the estimate at the remaining auto-stop interval. `RecordingMicrophone` pins the input ID for one take. A disconnect notification for that input mutes capture and closes an active microphone segment. Reconnecting the same device enables manual unmute.
