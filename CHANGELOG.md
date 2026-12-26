# Changelog

## 0.7.1 — 2026-12-27

- Keep the selected region and aspect lock when applying unchanged output dimensions, even at a lower quality setting.
- Hold the last picture through a longer audio ending when saving a single take.
- Refresh available space across short segments and account for temporary audio in the remaining time estimate.
- Match VoiceOver labels and quit prompts to the current recording action. Simplify settings, preset selection and file actions.

## 0.7.0 — 2026-12-26

- Choose a recording preset or save your own, enter exact output dimensions, keep named regions per display and show an optional outline outside the crop.
- Browse and search the last ten recordings. Preview, trim, rename or drag a video to another app.
- Show estimated time remaining and keep the microphone muted when a disconnected input returns. Organize settings into four tabs and check GitHub releases on demand.
- Fix intermittent silence and stalls when exporting multi-part recordings in succession. Keep the last picture visible when the microphone continues recording over a still screen.

## 0.6.1 — 2026-12-26

- Reduce brief audio dropouts at microphone changes and pause/resume joins. Keep muted intervals silent and preserve video timing.

## 0.6.0 — 2026-12-26

- Trim the start and end of a recording to a new MP4. Lock region proportions and customize filename prefixes and dates.
- Record the same target again, access ten recent videos from the menu bar and monitor both audio levels. Toggle an enabled microphone with a customizable Command-Shift-M shortcut.
- Recover readable parts of interrupted recordings across restarts. Show free space in settings and warn when the recording volume has less than 1 GB available.

## 0.5.1 — 2026-12-25

- Preserve the last still image through the end of a recording, including after pause and resume. This fixes clips that ended early in some players.
- Add regression tests for static endings, black frames and 30/60 fps capture settings.

## 0.5.0 — 2026-12-25

- Switch between Simplified Chinese, English and the system language. Organize settings into Record, Mic and General.
- Set a 1–1440 minute active recording limit, highlight clicks and choose a 3840, 1920 or 1280 pixel limit for the longer edge.
- Optionally hide the toolbar when capture starts. Bring it back after saving without activating EasyRec.
- Preview the last video inline, copy the file or rename it from the toolbar.
- Render silent gaps in single-track exports for decoders that replay audio across MP4 edits.
- Report progress for multi-segment exports. Retry a failed save in the current folder or choose another folder before retrying.
- Keep the previous target when a replacement is cancelled. Remember the last confirmed crop per display, with a setting to clear saved regions.
- Reset the input-test button when microphone access fails or the device disconnects.
- Choose a display or region from the toolbar menu. Move and resize a crop before recording, then reopen it without another picker round trip.
- Show the selected target, output pixels and an on-demand still preview.
- Show countdown, elapsed time and pause state in the menu bar.
- Mute and restore an enabled microphone without changing future recordings. Switching during capture starts a new segment and may cause a brief gap.
- Customize the three global shortcuts and keep previous bindings when new ones conflict.
- Distinguish a pending microphone prompt from capture startup and clear stale playback actions when a new session begins.

## 0.2.1 — 2026-10-23

- Keep region selection visible and accept the first drag after the system screen picker, without requiring a Dock click.

## 0.2.0 — 2026-10-23

- Remember audio switches, input device, cursor, frame rate and countdown settings.
- Add global start/stop, toolbar visibility and pause/resume shortcuts.
- Add a cancellable 0/3/5-second recording countdown.
- Select a screen region after the macOS sharing picker (macOS 15.2+).
- Select a microphone and test its input level without saving audio.
- Pause capture and join completed segments into one MP4 on stop; retain segments if saving fails.

## 0.1.0 — 2026-10-14

- Organize the application into app lifecycle, capture, and interface modules.
- Introduce a new light EasyRec icon.
- Publish English and Chinese project documentation, a contribution guide, and the MIT license.
- Screen and window recording with ScreenCaptureKit.
- System audio, microphone, mouse pointer, and 30/60 fps options.
- H.264 / MP4 output with proportional resolution limits.
- Remembered output directory and automatic recording filenames.
- Compact white toolbar, settings popover, and menu bar recording controls.
- Restore the toolbar after system content selection.

- Provide a universal DMG for Apple Silicon and Intel, with an Applications shortcut and installation instructions.
- Include a reusable DMG packaging script and build the installer in CI.

The download has an ad-hoc signature and is not notarized by Apple. Runtime verification is currently limited to Apple Silicon; Intel is cross-compiled.
