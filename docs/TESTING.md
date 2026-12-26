# Testing EasyRec

Run the relevant checks from the repository root on a Mac with the [build toolchain](../README.md#build-and-contribute). The [CI workflow](../.github/workflows/ci.yml) runs the offline Swift and media checks and builds a universal installer for pull requests, pushes to `main` and manual runs.

## Offline checks

| Command | What it checks |
| --- | --- |
| `zsh scripts/test.sh` | Swift checks for geometry, presets, preferences, shortcuts, timers, microphone state, preview conversion, file operations, history and update parsing |
| `zsh scripts/test-media.sh` | Generated MP4 files, audio continuity, video timing, trimming, recovery and failed-save retries. Requires `python3`, `ffmpeg` and `ffprobe`. |
| `zsh scripts/build-app.sh` | Release compilation and bundling for the current architecture |
| `zsh scripts/build-dmg.sh` | Universal packaging and ad-hoc signing. See [Releasing](RELEASING.md) for installation checks. |

The Swift checks use isolated preferences and local release data. They exercise the recording configuration without opening the picker or microphone. The media script prints the fixture folder under `build/`. Its main regression cases include the following.

- **Repeated exports.** The fixture ends a tone 10 ms early and starts the next with 25 ms of silence. Twelve consecutive exports in one process should preserve a separate 180 ms pause. The decoder scans the expected tone intervals in 1 ms windows and flags quiet runs of 5 ms or longer.
- **Static endings.** An MP4 edit extends one second of samples to three seconds. Check the single and joined durations and decode the final picture of 30 and 60 fps joins. A second fixture keeps audio going for 250 ms past the video to test the held picture and sound in single and multi-part saves.
- **Trimming.** Cut between keyframes and within a static ending. Inspect the retained frames, both audio tracks, the intentionally silent interval and the timestamps. Export twice beside the same original.
- **Recovery.** Preserve occupied destinations and source parts on failure. Retry in another folder, check progress and temporary audio cleanup, and recover readable parts in order.

## Background capture

Run `zsh scripts/test-capture.sh` in an interactive Mac session with WindowServer. This opt-in test captures only its own generated window. Its painted area stays outside the displays, with a transparent margin behind the desktop. The runner uses isolated preferences and prints its output folder under `build/`. It uses no system picker, keyboard input, microphone or system audio.

1. **Record.** Save a preset and named region, then capture a moving test pattern and a still ending. Check the crop, paused time, disk space and remaining time. Near the end of each movie the test samples the center, corners and edge midpoints for a black picture or red marks from outside the crop. Repeat the take, rename an older file and trim a copy.
2. **Interrupt.** Reload the preset and crop in a second process. Exit while paused after the first segment finishes.
3. **Recover.** Relaunch and save the completed segment. Check its duration and history, then clear history and confirm the recording remains on disk.

## Manual checks

Use non-personal content. Test the paths affected by the change and record the macOS version, hardware, display scale, audio sources and observed results. The background test bypasses the system picker and uses a generated border. Check the real overlay, focus handoff, permissions and audio separately.

| Scenario | Steps and expected result |
| --- | --- |
| Source and focus | Select a screen or window. The toolbar returns with the target. Refresh the preview, cancel a replacement and check the file matches the original target. Close a recorded window and try **Again**. You should be able to choose a new source. |
| Region on macOS 15.2+ | Try Retina and secondary displays. Confirm a display and immediately draw without clicking the Dock. Switch ratios, drag a corner, use Option-arrows and cancel an edit. Verify the last confirmed crop is intact. |
| Output size | On a 2× display with Small quality, select 960 × 540 points. Open Size and apply the displayed 1280 × 720 pixels unchanged. The rectangle and ratio lock should stay put. Test an explicit preset separately. |
| Saved regions and outline | Save two regions, disable automatic memory and check both remain. The outline stays outside the video, turns orange on pause and disappears on stop. Try a crop touching a screen edge. |
| Presets and timing | Switch presets in the menu bar. Replace and remove a custom preset. Check the device and save folder. Set auto-stop to one minute and pause for ten seconds. Expect about a minute of video. Repeat with still content. |
| Frame rate and pointer | Use continuous motion at 30 and 60 fps. Check encoded frames and actual dimensions at each quality. Static scenes can yield a lower frame rate. Test native click rings with the cursor shown and hidden. |
| Static ending | Record two seconds of motion and five seconds of stillness, pause, resume and repeat. Expect about 14 seconds of video with the correct final image. Repeat with a still second segment. |
| Keyboard and focus | Cancel the countdown using Escape and the record shortcut. Swap shortcuts, reject duplicates and test physical keys from another app. Pause and stop from the menu bar. Check the quit message during countdown, recording and export. The clock freezes on pause. Automatic hiding restores the toolbar without taking focus. A manually hidden toolbar stays hidden. |
| Microphone | Test default and external inputs. Close the test panel to stop metering. Disconnect the selected mic while recording and while paused. Reconnect the same device, confirm it stays muted, then unmute. System Default should follow the current input on the next take. |
| Audio continuity | Record silence, each source alone and both together. Use distinct tones for system audio and a virtual microphone. Mute, unmute, pause and resume. Inspect the decoded audio around each cut. The microphone tone should disappear on mute while system audio continues. |
| Space and retry | Check the estimate after five active seconds and across repeated short takes within a session. Check the low-space warning on a test volume. After a failed save, change folders and retry. Verify the resulting MP4 plays. |
| Files and library | Set a prefix and turn off dates. Record twice and expect `-2.mp4` on the second file. Restart and check the folder. Search, rename an older video, reject a duplicate name, copy and reveal it. Drag a thumbnail and the toolbar filmstrip to another app. Move a file externally, refresh and remove the unavailable entry. Clear history and verify the files remain. |
| Trimming | Drag both handles, fine-tune by 0.1 seconds, play the selection and cancel. Repeat and export. Both the original and the trimmed copy should appear in recent recordings. |
| Language and updates | Check all four tabs, tooltips and menu bar labels in both languages. Click **Check for Updates**. Verify the current-version message, release and download links from an older build, and the GitHub link on network failure. |

## Interface references

Use the examples below to check that the recovery notice and pause controls fit the 440-point toolbar and that shortcuts and the filename preview fit the 304-point settings panel.

<img src="images/unfinished-recording.png" width="440" alt="Recovery notice on the toolbar">

<img src="images/paused-toolbar.jpg" width="440" alt="Paused recording controls">

<img src="images/global-shortcuts.png" width="304" alt="Four global shortcuts"> <img src="images/file-naming.png" width="304" alt="File naming with a sample prefix">
