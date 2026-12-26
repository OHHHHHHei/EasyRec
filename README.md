<p align="center">
  <img src="Resources/AppIcon.png" alt="EasyRec" width="112">
</p>

<h1 align="center">EasyRec</h1>
<p align="center">A little toolbar. A clear recording.</p>
<p align="center">Native screen recording for macOS · Swift · MIT</p>
<p align="center"><a href="README.zh-CN.md">简体中文</a></p>

Record a screen, window or region with system audio, a microphone or both. EasyRec saves an H.264 MP4 to your chosen folder and lets you trim a copy.

**[Download EasyRec 0.7.0](https://github.com/OHHHHHHei/EasyRec/releases/download/v0.7.0/EasyRec-0.7.0-universal.dmg)** · Apple Silicon and Intel · macOS 15+ · Region capture requires macOS 15.2+.

Quit any running copy. Open the DMG, drag `EasyRec.app` into **Applications**, eject the disk image and launch EasyRec from Applications.

The app is ad-hoc signed and lacks a Developer ID signature and Apple notarization. If macOS blocks the first launch, confirm you trust the source and follow [Apple's instructions](https://support.apple.com/102445). Testing has been on Apple Silicon. The Intel build is cross-compiled.

## Make your first recording

1. Click **Screen** or **Window**. Confirm the source in the macOS picker. Check the output dimensions and click **Preview** to see a still frame.
2. Click **System** and **Mic** to choose your audio. Blue means on. To select an input or test its level, right-click **Mic** or open **Settings → Sound**.
3. Click **Record**. You can cancel the countdown, pause and resume, or stop from the toolbar or menu bar. Paused time stays out of the video.
4. Click **Stop** to save. Use **Preview** to watch the result, **Finder** to locate it or **Again** to record the same target in a new file.

The default folder is `~/Movies/EasyRec`. Under **General**, choose a **Save Folder**, **File Naming** prefix and date format. With dates off, duplicate names become `Demo.mp4`, `Demo-2.mp4` and so on.

## Set up a recording

Choose a preset in **Settings → Record** or the menu bar. All three hide the toolbar during recording. Use the sliders beside the preset to save, replace or delete your own. Applying a preset preserves your input device, folder and naming rules.

| Preset | Long edge | Target rate | Audio | Extras |
| --- | --- | --- | --- | --- |
| Meeting | 1920 px | 30 fps | System and mic | Starts immediately |
| Tutorial | 1920 px | 30 fps | System and mic | 3-second countdown, click highlights |
| High Quality | 3840 px | 60 fps | System | 3-second countdown |

<p align="center">
  <img src="docs/images/record-settings.png" alt="Tutorial preset with Standard quality, 30 fps and a three-second countdown" width="304">
</p>

**High**, **Standard** and **Small** limit the longer edge to 3840, 1920 and 1280 pixels. Smaller sources keep their size. Static scenes may produce fewer frames. Choose a 0, 3 or 5-second countdown. **Auto-stop** counts 1–1440 minutes of active recording.

Under **Screen**, choose whether to show the cursor, highlight clicks or hide the toolbar automatically. An automatically hidden toolbar returns after saving without taking focus. Click × to hide it manually and use the menu bar to bring it back.

### Record a region

Click the arrow beside **Screen** and choose **Select Region…**. Confirm the display, then drag a rectangle or press Space for a centered selection.

- Click **Size** or the pixel dimensions to choose a preset or enter two even numbers. The display and quality determine the available sizes. Applying unchanged dimensions keeps the crop and aspect lock.
- Drag inside to move or use an edge or corner to resize. Lock the aspect ratio to 16:9, 4:3, 1:1 or 9:16. Arrow keys move the region, Option-arrows resize it and Shift increases the step to 10 points.
- Return confirms, Delete resets and Escape cancels. Click **Region** to edit again. Cancelling keeps your previous target.

<p align="center">
  <img src="docs/images/region-size.png" alt="Region size picker set to 1920 × 1080 output pixels" width="350">
</p>

**Saved** keeps named rectangles per display. Turning off **Remember last region** clears the automatic selection and keeps your named regions. **Show region outline** draws red lines outside the crop and turns them orange on pause. Lines disappear where the crop meets the edge of the display.

## Control the recording

| Default shortcut | Action |
| --- | --- |
| ⌘⇧R | Start, stop or cancel the countdown. After saving, record the previous target again. |
| ⌘⇧E | Show or hide the toolbar. |
| ⌘⇧P | Pause or resume. |
| ⌘⇧M | Mute or restore a microphone enabled before recording, even while paused. |

Customize or reset these under **General → Global Shortcuts**. Click **Save** to apply. Duplicate or unavailable keys leave your previous shortcuts active.

The bars below **System** and **Mic** show live levels. EasyRec keeps the same microphone for a take, even with **System Default**. If it disconnects, recording continues muted. Reconnect the same device and click **Muted** to resume. Pausing or switching the mic during capture creates separate segments. EasyRec joins them when you stop. Sound missed during a restart cannot be restored.

## Find, trim and share

Open **Recent Recordings → Manage Recordings…** in the menu bar or click the clock after saving. Search the last ten filenames. Click the play icon to preview, or use **···** to play in another app, rename, copy or reveal a file in Finder.

<p align="center">
  <img src="docs/images/recording-library.png" alt="Recent recordings with search, thumbnails, durations, dimensions and file sizes" width="448">
</p>

- **Trim** in Preview lets you drag the endpoints or adjust them in 0.1-second steps. Play the selection and choose **Export Copy** to save a `-trim` MP4 beside the original.
- Drag a thumbnail or the toolbar filmstrip to another app. Removing an entry or clearing history keeps the MP4 on disk.

### Space and recovery

After five seconds of active recording and the first file writes, EasyRec estimates time left from disk space, file growth and the auto-stop limit. The estimate allows for the final video and temporary audio. It varies with the content and disk activity. Below 1 GB the app warns you. The estimate itself never stops recording.

If saving fails, change the destination if needed and choose **Retry Save**. EasyRec keeps the original parts in a `.segments` folder. After restarting, open **Unfinished Recordings** in the menu bar to recover readable parts to the current folder. Incomplete files may be unreadable. Forgetting an entry leaves the files on disk.

## Privacy and updates

Recordings stay on your Mac. EasyRec has no accounts, analytics or upload feature. macOS manages screen selection and permissions. Microphone access is requested for recording with the mic on or an explicit level test. Testing stops when you close the panel and never saves or plays audio.

**General → Check for Updates** contacts GitHub on demand. Downloads and installation are manual. Choose the system language, Simplified Chinese or English under **General → Language**. macOS controls the language of system dialogs.

## Build and contribute

Use Xcode 26 or its Command Line Tools with the macOS 26 SDK or later. EasyRec uses Swift Package Manager and has no third-party runtime dependencies.

```sh
git clone https://github.com/OHHHHHHei/EasyRec.git
cd EasyRec
zsh scripts/test.sh
zsh scripts/build-app.sh
open build/EasyRec.app
```

Run the app bundle so macOS can read the microphone usage description. For export tests, install FFmpeg and run `zsh scripts/test-media.sh`.

[Architecture](docs/ARCHITECTURE.md) · [Testing](docs/TESTING.md) · [Contributing](CONTRIBUTING.md) · [Releasing](docs/RELEASING.md) · [Changelog](CHANGELOG.md) · [Icon assets](Resources/README.md)

Source code, documentation and the EasyRec icon are available under the [MIT License](LICENSE).
