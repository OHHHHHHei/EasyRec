# Architecture

EasyRec has one Swift Package Manager executable target. The app runs on macOS 15+, with region capture on 15.2+. Building requires the macOS 26 SDK or later for the glass toolbar. Earlier systems use an AppKit visual effect.

| Directory | Responsibilities |
| --- | --- |
| [App](../Sources/EasyRec/App) | Menu bar, app lifecycle, floating panel, shortcuts, language and release checks |
| [Capture](../Sources/EasyRec/Capture) | Session state, recording options, geometry, audio, export and file history |
| [UI](../Sources/EasyRec/UI) | Toolbar, settings, region editor, preview, recording library and recovery actions |
| [Resources](../Resources) | Bundle identity, icon and localized microphone permission text |
| [Tests](../Tests) and [scripts](../scripts) | Standalone checks, live capture tests, app packaging and DMG creation |

## Session ownership

`RecorderModel` owns the active recording on the main actor. SwiftUI observes its state from the toolbar, menu bar and library. `RecorderWindowController` owns the floating panel and restores it after saving only if EasyRec hid it automatically. `RecordingShortcuts` registers Carbon hot keys and reuses registrations when actions swap.

| Action | State change |
| --- | --- |
| Start | `idle → starting → recording`, with separate phases for microphone permission and countdown when needed |
| Pause | `recording → pausing → paused` after the current file finishes |
| Resume | `paused → starting → recording` with the same target and crop |
| Mute or unmute while recording | `recording → switchingMicrophone → recording` across a segment boundary |
| Stop | `recording → finishing → idle` or `paused → finishing → idle` |
| Stop request fails | `stopFailed` keeps the stream available for retry and blocks a new recording |

The model retains the stream and output until the recording finishes. Delegate callbacks return to the main actor and check the stream or output identity before changing state. This keeps a delayed callback from clearing a newer session.

## Source and geometry

The macOS picker supplies an `SCContentFilter`. A confirmed replacement updates the target. Cancelling leaves the previous target intact. `PreviewFrame` uses the same filter and crop in a silent stream, takes one frame in memory and stops.

- `CaptureRegion` works in display-local points with a top-left origin. `RegionSelectionController` hosts the editor on the selected display.
- `CaptureGeometry` applies the display scale and quality limit to get even output dimensions for H.264. Both the toolbar and the stream use those dimensions. `RegionSizing` converts an explicit pixel size to a source rectangle. An unchanged size preserves the current crop when quality limits the output.
- `RememberedRegions` stores the last confirmed crop per display. `SavedRegions` stores named crops independently. `RecordingOutline` draws click-through strips outside the crop.

## Capture and timing

`RecorderPreferences` builds the stream configuration. Presets group capture options while keeping the input device, output directory and naming rules separate. `SCRecordingOutput` writes H.264 video to numbered MP4 parts. Its start callback begins the active clock. `RecordingTimer` uses system uptime, so still frames count toward auto-stop and paused time does not.

`RecordingMicrophone` pins the input ID at startup, including the system default. Changing the live stream configuration would end its recording output, so a microphone toggle closes the current part and starts another. While paused it only changes the next part. A disconnect mutes the input until the user unmutes the reconnected device. The system audio setting stays unchanged.

`RecordingAudioMeter` tracks peak levels during recording. The separate `MicrophoneMonitor` opens a short-lived capture session only for an explicit level test. `RecordingEstimate` uses active time, bytes written and disk space to estimate how long recording can continue, capped by the remaining auto-stop interval. The disk check runs about every ten seconds across segment boundaries. The estimate allows for the final copy and budgets temporary audio at the uncompressed 48 kHz, 16-bit stereo rate per enabled source. It never triggers a stop.

## Saving and recovery

`RecordingSegments` chooses the export path based on the source tracks.

- An ordinary single part moves directly to the destination. If an MP4 edit list extends the last picture beyond the encoded samples, a passthrough export preserves that duration.
- Multiple parts are re-encoded across cuts to exclude pauses and avoid overlapping compressed samples. When audio outlasts video by more than one frame, even in a single part, the compositor holds the last picture through the audio tail.
- During composition, `AudioJoin` prepares one continuous 48 kHz stereo Apple Lossless file per audio track in the destination folder. This avoids repeated time scaling and offline mixing, which could stall or introduce silence. It works in blocks and mirrors up to 45 ms per edge from the same take, capped at 5% across both edges. Missing tracks stay silent and longer pauses remain intact. Temporary audio files are removed after success or failure.

`PendingRecording` stores the intended destination and frame rate in UserDefaults when the session starts. Recovery reads numbered parts from the corresponding `.segments` folder in order. A successful save removes the consumed parts and pending entry. Failed saves keep the original parts for retry. Unreadable and unrelated files stay on disk.

## Local data and updates

`RecentRecordings` keeps ten URLs and durations in UserDefaults. `RecordingDetails` loads thumbnails and metadata on demand. Renaming an older recording preserves the latest toolbar result. Trimming creates a new MP4. Clearing history removes only the index.

The only network request is a manual update check. `ReleaseInfo` compares the latest stable GitHub tag with the bundle version and builds a download link if the [expected installer](RELEASING.md) is present. Recordings stay local.
