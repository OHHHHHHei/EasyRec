<p align="center">
  <img src="Resources/AppIcon.png" alt="EasyRec" width="112">
</p>

<h1 align="center">EasyRec</h1>
<p align="center">A little toolbar. A clear recording.</p>
<p align="center">Native screen recording for macOS · Swift · MIT</p>
<p align="center"><a href="README.zh-CN.md">简体中文</a></p>

EasyRec keeps everyday screen recording close at hand. Choose a screen or window, turn on the audio you need, and save a video straight to your folder.

## Features

- A compact, movable toolbar with a bright glass surface.
- Screen and window capture with a target label, output dimensions and an on-demand preview.
- Independent system audio and microphone switches, input-device selection and an opt-in level test.
- Region capture (macOS 15.2+) using the system sharing picker before cropping.
- Pause/resume with a single final MP4 that excludes paused time.
- A cancellable 0/3/5-second countdown and remembered recording options.
- 30 or 60 fps, with an optional mouse pointer.
- H.264 / MP4 output, scaled proportionally to a maximum long edge of 3840 pixels.
- A remembered save folder, automatic filenames, and quick playback or Finder access.
- A menu bar timer and controls for pausing, muting and stopping while the toolbar is hidden.

Recordings stay on your Mac. The app has no account service, analytics, or upload feature. **General → Check for Updates** contacts GitHub only when you click it. If a newer version is available, open the release notes or download its installer yourself.

## Download and install

**[Download EasyRec 0.7.0](https://github.com/OHHHHHHei/EasyRec/releases/download/v0.7.0/EasyRec-0.7.0-universal.dmg)** — macOS 15+, Apple Silicon and Intel.

Open the DMG, drag `EasyRec.app` into **Applications**, then launch it from Applications. You can eject the disk image afterward.

This release is ad-hoc signed and has not been notarized by Apple. macOS may block the first launch. If you trust the release, follow [Apple's instructions for opening the app](https://support.apple.com/102445). Intel is cross-compiled; runtime testing so far has been on Apple Silicon.

## Build and run

Runtime: **macOS 15 or later**. Building requires **Xcode 26 or its Command Line Tools**, including the macOS 26 SDK or newer. The project uses Swift Package Manager and has no third-party runtime dependencies.

```sh
git clone https://github.com/OHHHHHHei/EasyRec.git
cd EasyRec
zsh scripts/build-app.sh
open build/EasyRec.app
```

Run the `.app` bundle so macOS can read its microphone permission description. You can also open `Package.swift` in Xcode to work on the source.

The local development build is not Developer ID signed or notarized. For universal DMG packaging, see [Releasing](docs/RELEASING.md).

## Record something

1. Click **Screen** or **Window**, then confirm the source in the system picker.
2. Enable **System** for system sound or **Mic** for narration. Blue means enabled.
3. Click **Record**, then **Stop** when you are done.
4. Click **Preview** for inline playback, **Play** for your default player or **Finder** to locate the file. **Copy** puts the MP4 file on the clipboard. **Rename** changes its name without overwriting other files.

The gear opens four tabs.

| Tab | Controls |
| --- | --- |
| Record | Presets, quality, frame rate, countdown and auto-stop |
| Sound | System and microphone switches, input device and level test |
| Screen | Auto-hide, cursor, click highlights, region memory, outline and selection |
| General | Language, global shortcuts, file naming, save folder and update check |

Choose a preset in **Record** or the menu bar before you start. **Meeting** uses both audio sources at 30 fps with a 1920 px limit. **Tutorial** adds a three-second countdown and click highlights. **High Quality** requests 60 fps up to 3840 px with system audio, the microphone off and a three-second countdown. All three hide the toolbar while recording. Use the sliders beside the preset to save, replace or delete your own combinations. Your input device, save folder and naming rules stay the same.

**High**, **Standard** and **Small** cap the longer edge at 3840, 1920 and 1280 pixels. Smaller sources keep their original dimensions. **Auto-stop** accepts 1–1440 minutes and excludes the countdown and pauses. Both the time limit and quality persist. Click highlighting uses the native macOS ring and works independently of cursor visibility.

New installations save to `~/Movies/EasyRec`. The × hides the toolbar. With **Auto-hide toolbar while recording** enabled, the toolbar hides after countdown and returns after saving without taking keyboard focus. A manually hidden toolbar stays hidden. Use the menu bar to stop the recording or reopen the toolbar.

### Name and trim recordings

In **General → File Naming**, choose a prefix and date format. Turn the date off for names like `Demo.mp4`. EasyRec adds a number such as `Demo-2.mp4` if the name is taken.

After recording, open **Preview → Trim**. Drag the ends of the timeline or adjust them in 0.1-second steps. Play the selection, then choose **Export Copy**. EasyRec saves a new MP4 beside the original with a `-trim` suffix and adds it to recent recordings.

### Check the frame

Open the arrow beside **Screen** and choose **Select Region…**. Confirm the display, then drag a rectangle or press Space for a centered selection. Choose Free, 16:9, 4:3, 1:1 or 9:16 in the selection bar. Drag inside to move it or drag an edge or corner to resize. Arrow keys move the selection. Option plus arrows resizes it. Add Shift for 10-point steps. Return confirms, Delete resets and Escape cancels.

Click **Size** or the current pixel dimensions to pick a size like 1920 × 1080 or enter two even numbers. Your screen and quality setting determine the available sizes. Use **Saved** to name and reuse several regions on the same display. Move the rectangle if needed and confirm. With **Show region outline** enabled, red lines sit just outside the crop and turn orange on pause. Edges flush with the display have no room for a line.

The toolbar shows the output size in pixels. Click **Preview** for a still frame that stays in memory. Click **Region** to adjust the same crop again. Cancelling a new selection keeps the previous target. EasyRec remembers the confirmed rectangle for each display. When selecting a screen again, confirm the display in the system picker and review the remembered region. Turn off **Remember last region** to clear automatic selections. Named regions remain available.

### Control the recording

Enable the microphone before recording to mute or restore it from the toolbar or menu bar, even while paused. This keeps the system audio setting and the next recording's microphone preference intact. Switching during capture starts a new segment. When you stop, EasyRec joins the segments into one MP4 and smooths short audio gaps at the cuts. The recording cannot recover sound missed while the stream restarts.

By default **Command-Shift-R** starts or stops recording and cancels a countdown, **Command-Shift-E** toggles the toolbar, **Command-Shift-P** pauses or resumes, and **Command-Shift-M** mutes or restores an enabled microphone. During recording, bars below System and Mic show the live input levels. Edit or reset these bindings under **Settings → General → Global Shortcuts** and click **Save**. If a combination is duplicated or unavailable, the previous bindings stay active.

EasyRec keeps the same microphone for each recording, even when using System Default. If it disconnects, the toolbar and menu bar warn you and recording continues muted. After reconnecting the same device, click the muted microphone or press **Command-Shift-M** to resume audio.

Microphone settings are also available by right-clicking the microphone tile. The level test starts only after you request it, never saves or plays audio, and stops when its popover closes. Microphone access is requested for recording or an explicit input test. macOS handles screen-sharing selection and any required permissions. Settings apply to the next recording.

Choose **System**, **简体中文** or **English** under **General → Language**. System dialogs follow macOS.

After saving, **Again** or the start shortcut records a new file using the previous target and crop in this session. If the window closed or access expired, select the source again. Open **Recent Recordings → Manage Recordings…** in the menu bar or click the clock after saving. Search the last ten filenames and check thumbnails, duration, dimensions and file size. Click the play icon to preview or trim any available recording. The ··· menu offers playback, rename, copy, Finder and removal. Drag a thumbnail or the filmstrip on the toolbar to share a file with another app. Removing an entry or clearing history leaves the MP4 on disk.

When joining segments, the toolbar and menu bar show export progress. If saving fails, choose **Retry Save** before quitting or starting another recording. You can change the save folder first. If you restart EasyRec, open **Unfinished Recordings** in the menu bar to recover readable parts to the current save folder. Forgetting an entry leaves the files on disk. An interrupted file that never finished writing may be unreadable. This list tracks sessions started with recovery support.

**General → Save Folder** shows free space. After five active seconds and the first file writes, the toolbar and menu bar estimate remaining time from the average recording rate, free space and any auto-stop limit. This allows room to export a copy. Actual time varies with the picture and other disk activity. Below 1 GB, a warning takes priority. The estimate itself never stops recording.

## Development

```sh
zsh scripts/test.sh
zsh scripts/build-app.sh
```

The standalone checks cover capture dimensions, crop editing, shortcut persistence, preview conversion and microphone configuration without XCTest. With FFmpeg installed, run `zsh scripts/test-media.sh` for segment concatenation, two-track audio and failed-save preservation checks. Actual video, audio, and permission behavior need an interactive check on macOS.

- [Architecture](docs/ARCHITECTURE.md)
- [Testing](docs/TESTING.md)
- [Contributing](CONTRIBUTING.md)
- [Releasing](docs/RELEASING.md)
- [Changelog](CHANGELOG.md)
- [Icon assets](Resources/README.md)

EasyRec supports trimming the beginning and end of a recording. Camera overlays, timeline editing and automatic zoom are still unavailable. Pausing closes the current segment and resuming creates another. When you stop, EasyRec joins them locally. Joining audio tracks needs temporary disk space in the destination folder. EasyRec removes the temporary audio files when export finishes or fails. If export fails, the original segments remain in a `.segments` folder beside the destination.

## License

Source code, documentation, and the included EasyRec icon are provided under the [MIT License](LICENSE).
