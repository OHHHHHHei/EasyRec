# Testing

## Automated checks

```sh
zsh scripts/test.sh
zsh scripts/test-media.sh  # requires ffmpeg and ffprobe
zsh scripts/build-app.sh
```

The standalone Swift runner checks Retina pixel conversion, the 3840-pixel limit for a 6K display, proportional even dimensions for portrait content, and invalid inputs. It works with Command Line Tools and does not depend on XCTest.

Preferences checks use an isolated defaults domain to verify first-launch values, persistence, and supported frame-rate/countdown options. For controls, check that Escape or the record button cancels the countdown without creating a recording, and that Command-Shift-R and Command-Shift-E work while another app is active. The settings panel reports hot-key registration conflicts.

Shortcut checks use a separate defaults domain to exercise swaps and all 180 supported combinations. Configuration checks compare the preview and recording crop, convert a generated BGRA buffer into a preview frame, and verify microphone toggles with system audio on and off. They do not activate the picker or open a microphone.

The capture check loads a saved preset and named region in a second process. It records a private test window with red marks just outside the requested crop. Inspect the edges of the resulting video for leaks. On a real display, check the optional outline across pause and stop, including an edge that meets the display boundary. Switch presets from the menu bar, save a custom one and check that deleting it keeps the selected device and output folder.

After recording two videos, open Manage Recordings, search part of a filename, rename the older video and export a trimmed copy. Drag a thumbnail and the toolbar filmstrip to a receiving app. Move a file outside EasyRec and refresh. Confirm it is unavailable and removable. Clear the list and verify the videos remain on disk.

Record for more than five seconds with auto-stop set. Check the time estimate during motion and pause. Disconnect the selected input during recording and when paused. Reconnect the same device, confirm that it stays muted, then unmute. On the next take, check that System Default follows the current input again.

Open all four settings tabs in both languages. Check for Updates should contact GitHub only on button press. Check the current-version message, the download and release links for an older build, and the retry and GitHub link when offline. The automated release checks use local fixtures.

Region checks cover reverse drags, movement, resizing, minimum size and clipping to screen-local bounds. Manually check region selection on Retina and secondary displays, including Escape cancellation. Region capture uses the system sharing picker followed by a crop overlay on the selected display, and requires macOS 15.2 or newer. In microphone settings, test the default and an external input, close the popover to stop metering, then disconnect the selected device: the app should ask for a new device rather than silently recording another input.

The application build checks compilation and bundle packaging. Neither command proves that macOS permissions, recorded audio, or file playback work.

GitHub Actions runs the dimension checks and universal DMG packaging on a macOS runner for pushes and pull requests.

For installer changes, run `zsh scripts/build-dmg.sh`, mount the resulting DMG, and check the included app and Applications shortcut. Confirm the two executable architectures and the minimum macOS version. Launch a copy of the packaged app on the available hardware; cross-compilation alone does not verify Intel runtime behavior.

Offline checks also exercise timer boundaries, language preferences, per-display crop memory, quality limits, native click configuration and real file renames in a temporary folder. The media runner tests export progress, retries into another folder and a 48 kHz stereo track with a silent middle segment.

The restart fixture ends audio 10 ms before the video and starts the next tone with 25 ms of silence. The test exports the same sequence 12 times in one process. It scans all expected tone intervals in 1 ms windows, flags quiet runs of 5 ms or longer and checks that a 180 ms pause stays in place. A separate case combines audio that outlasts the picture by 250 ms with a slow final video to check the last frame and sound. The retry checks verify that temporary audio is removed after successful and failed exports. For a live check, use a generated window with a continuous test tone and a different frequency on a virtual microphone. Toggle mute, pause, resume and inspect the decoded audio near each cut. Check that system audio continues while the microphone tone disappears and returns.

The media runner also extends a one-second video to three seconds using MP4 edit metadata. It checks single and joined output durations with AVFoundation and ffprobe and decodes the static tail of 30 and 60 fps joins to check for black frames.

The media checks trim between keyframes, verify both audio tracks and a silent interval, decode the retained frames, and check a selection wholly inside a static ending. They also export twice beside the same original.

## Background recording check

Run `zsh scripts/test-capture.sh` in an interactive macOS session. This opt-in check captures a generated window belonging to the test process. The painted area is outside the displays, with a transparent margin behind the desktop to keep WindowServer delivering frames. No picker, keyboard events, microphone or system audio are used.

The runner checks the cropped MP4, paused time, a static ending, available space, repeat recording, a 16:9 crop, a custom name, a trimmed copy and history across renames and relaunches. It then exits while paused and recovers the finished segment in a new process. Each run uses its own preferences and prints its output folder under `build/`. The script requires WindowServer and runs separately from the offline CI checks.

### Interface references

These views were rendered offscreen using sample data in Simplified Chinese. Check that the recovery notice fits the 440-point toolbar and that all four shortcuts and the filename preview fit their 304-point panels.

<img src="images/unfinished-recording.png" width="440" alt="Recovery notice on the toolbar">

<img src="images/global-shortcuts.png" width="304" alt="Four global shortcuts"> <img src="images/file-naming.png" width="304" alt="File naming with a sample prefix">

## Interactive recording check

Set a custom prefix and disable the date. Record twice without renaming the first take and check that the second name ends in `-2.mp4`. In the region overlay, switch between each ratio, resize with a corner and Option-arrow keys, and return to Free. After recording, choose Preview → Trim, drag both handles, fine-tune with the steppers and play the selection. Cancel once, then export a copy and confirm both videos are in Recent Recordings.

Use a short recording with non-personal content. Confirm the selected source, start, stop, then play the resulting file.

| Scenario | Expected result |
| --- | --- |
| Screen capture | The chosen screen is recorded and the toolbar returns after selection |
| Window capture | The chosen window is recorded |
| Audio combinations | No audio, system audio, microphone, and both inputs behave as selected |
| 30 / 60 fps | Use continuous motion. Compare complete ScreenCaptureKit frames with encoded frames. Static content can yield a lower average frame rate. |
| Static ending | Record two seconds of motion and five seconds of stillness. Pause, resume, and repeat. Check for roughly 14 seconds of video with the correct picture held through the end. Repeat with a completely still second segment. |
| Cursor disabled | The pointer is omitted from the recording |
| Custom save folder | The file appears in the chosen folder; the setting survives a restart |
| Repeated recording | Again reuses the same target and crop, saves a separate file, and allows a fresh selection after a closed window |
| Recent recordings | Play, copy, reveal and remove an entry. Clear history and confirm the original files remain |
| Audio levels | Confirm both levels change independently. Command-Shift-M toggles an enabled mic from another app. Check silence, pause and resume |
| Region editing | Move and resize with the mouse and keyboard. Reopen a confirmed region, cancel an adjustment and check the previous size is retained |
| Preview | Refresh a still, close it and record the same target. Compare the file dimensions and crop with the preview |
| Hidden toolbar | The menu bar shows the countdown and elapsed time, freezes on pause, resumes and stops the recording |
| Microphone | Mute and restore during capture and while paused. Check the saved audio with and without system sound, and check the next recording retains the preferred input |
| Global shortcuts | Swap actions, restart, check the keys from another app, reject duplicates and restore defaults |
| Cancel selection | Cancelling a replacement keeps the old target. A new session proposes the last confirmed crop on that display |
| Automatic hiding | After countdown the toolbar hides. After saving it returns without taking focus. A manually hidden toolbar stays hidden |
| Auto-stop | Set one minute, pause for ten seconds and check the output runs about a minute. Repeat on a static screen |
| Quality and clicks | Check actual dimensions in all three presets. Check click rings with the cursor shown and hidden |
| Saved file | Preview, copy, rename and reveal one MP4. Confirm an occupied name is rejected |
| Retry | After a failed export, change folders and retry. Check progress and the final MP4 |
| Languages | Switch between Chinese and English. Verify shortcuts, crop controls, tooltips and menu bar labels |

Long recordings, device changes, low disk space, and capture interruptions need separate manual checks when changes affect those paths.

## Current verification scope

The initial implementation has been built and opened on Apple Silicon with macOS 26. Screen recording, system audio, and microphone capture have been confirmed through interactive user testing. The standalone dimension checks also pass.

For the 0.1.0 download, the universal DMG was mounted, both executable architectures and the macOS 15 minimum were inspected, and the packaged application was copied out and launched successfully on Apple Silicon. Its ad-hoc bundle signature was valid. This packaging check did not repeat a full recording or simulate a fresh download's Gatekeeper prompts.

This is not a compatibility or performance certification. Audio synchronization, long sessions, failure recovery, Intel hardware, and macOS 15 still need broader coverage. Interface-only changes are checked by building and opening the affected controls rather than claiming a new recording test.


## Feature-branch media checks

With FFmpeg installed, run `zsh scripts/test-media.sh`. It generates non-personal video/audio fixtures, concatenates three one-second segments (including a silent middle segment), checks both audio tracks and the final duration, checks strictly ordered video decode timestamps including trimmed H.264 joins, decodes the result, and verifies single-segment saving and source retention on a destination collision. Generated media stays under ignored `build/` for inspection.

A successful synthetic media check does not certify live audio synchronization or device hot-unplug recovery. The dated checks below describe earlier builds. They do not validate the unreleased features.


On the integrated feature branch, the app was opened and the microphone input meter showed live values and returned to zero when stopped. A real window session passed countdown cancellation, recording, pause, resume, a second pause and stopping while paused. The resulting 46.08-second H.264 MP4 decoded successfully; this run had both audio inputs disabled. The region overlay opened through the system picker and Escape restored the toolbar. Automated Command-Shift-P injection reached TextEdit's Page Setup command instead of the recorder. On the final build, the user physically confirmed that Command-Shift-E hides and shows EasyRec from another foreground app. Physical start/stop and pause/resume shortcuts remain to be checked. Multi-display crop accuracy still needs a completed drag-and-record check.

![Paused compact toolbar](images/paused-toolbar.jpg)

The initial live export exposed overlapping compressed timestamps at a join. Multi-segment saving now applies an AVVideoComposition during export to force re-encoding; synthetic GOP-trim and ordered-timestamp checks pass after that fix. The final export path was subsequently exercised with live audio capture as described below.


### Live audio follow-up — 2026-10-23

On the final universal build, a generated 180-second grid video with a white flash and 880 Hz tone every second was opened in a local player. Its window title was verified in the system sharing picker before recording. Both system sound and microphone were enabled; the user accepted the renewed macOS microphone authorization prompt.

The session recorded three segments, resumed twice, and stopped while paused. The first segment captured the test player at its end screen; the test clip was restarted before the second segment. The saved 62.776667-second MP4 contains 2164 × 1320 H.264 video and one stereo audio stream with both inputs enabled. It opened through EasyRec's Play button and played in the local player. Full-file FFmpeg decoding succeeded; video DTS values strictly increased and PTS values were unique. The temporary segment directory was removed after the successful save.

Copies of the second and third source segments were retained locally before saving. At 2, 8 and 14 seconds in each segment, two-second audio samples were matched against the final file by waveform cross-correlation. Correlation rounded to 1.0000. Comparing their audio placement against the median placement of the visual flashes estimated an additional audio/video shift of about 19 ms and 25 ms respectively, constant within each segment. Flash timing was sampled at 60 Hz, so these are approximate measurements. This check found no growing offset introduced by the joins. Microphone environmental sound interfered with absolute tone-onset detection; it does not establish separate microphone latency or clean-source absolute synchronization.

The built-in Retina display's region overlay opened through the sharing picker, and Escape returned to a usable toolbar. Two automated drag attempts, including a fresh app binding, failed in the automation tool with `noWindowsAvailable`. No region recording was started. Automated Command-Shift-R from the player did not trigger EasyRec; the tool's injected keys cannot stand in for physical global-hotkey validation. These remain unverified rather than passed.

All standalone and synthetic media checks passed again. Live recordings and analysis files remain local and are not included in the public repository. No recording or microphone preview is left running; microphone recording was restored to its original disabled setting.


### 0.2.0 installer — 2026-10-23

The universal DMG was built from the merged source with version 0.2.0 / build 2. Its mounted contents included EasyRec.app, the Applications shortcut, installation instructions and the license. A copy extracted from the DMG retained a valid ad-hoc signature and contained arm64 and x86_64 executables, both with a macOS 15.0 minimum. That copy launched on Apple Silicon and displayed the new region, countdown, microphone and shortcut settings while retaining the existing save directory. The disk image was then ejected. This packaging check did not repeat a recording or simulate a freshly downloaded app's Gatekeeper prompts.


### Region selection focus fix — 2026-10-23

After a user reported needing to click EasyRec in the Dock after choosing a display, the region panel was changed to remain visible while the app is inactive and to accept input without an application-activation click. The local release configuration compiled successfully. The user then tested the fixed local build and confirmed the extra Dock click was no longer needed. This confirms the reported focus handoff, not pixel-accurate crop output across every display.


### 0.2.1 installer — 2026-10-23

After the region-focus PR passed CI and was merged, a universal DMG was built with version 0.2.1 / build 3. Its app was copied to Applications and launched successfully on Apple Silicon. The installed bundle contains arm64 and x86_64 executables and has a valid ad-hoc signature. Duplicate local app bundles and older installers were moved to the user's Trash; recordings and settings were retained. The image was ejected after installation.
