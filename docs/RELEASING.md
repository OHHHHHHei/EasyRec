# Releasing EasyRec

Run the commands from the repository root on a Mac with the [build toolchain](../README.md#build-and-contribute), FFmpeg and GitHub CLI. Use the same shell for all steps.

## Prepare the version

On `main`, update `CFBundleShortVersionString` and increment `CFBundleVersion` in [Info.plist](../Resources/Info.plist). Move the changes into a dated section of [CHANGELOG.md](../CHANGELOG.md).

```sh
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
tag="v$version"
dmg="dist/EasyRec-$version-universal.dmg"
echo "https://github.com/OHHHHHHei/EasyRec/releases/download/$tag/${dmg##*/}"
```

Update the version and direct download link in [English](../README.md) and [Simplified Chinese](../README.zh-CN.md). The in-app update check expects a `vMAJOR.MINOR.PATCH` tag and the exact DMG filename above.

## Build and test

```sh
zsh scripts/test.sh
zsh scripts/test-media.sh
zsh scripts/build-dmg.sh
```

The build combines arm64 and x86_64 executables. Mount the DMG and confirm it contains EasyRec.app, an Applications shortcut, installation instructions and the MIT license. Copy the app out of the image and check the version, both architectures and the macOS 15 minimum. Run a short [recording check](TESTING.md#manual-checks) on available hardware. Report which architectures you actually ran.

The staged app uses ad-hoc signing. It lacks a Developer ID signature and Apple notarization. Mention this in the download documentation and release notes, with [Apple's first-launch guidance](https://support.apple.com/102445).

## Publish and verify

Write `release-notes.md` with changes, system requirements, installation steps, signing status and test limits. Keep generated apps and installers out of Git.

```sh
git add Resources/Info.plist CHANGELOG.md README.md README.zh-CN.md
git commit -m "Release EasyRec $version"
git tag -a "$tag" -m "EasyRec $version"
git push --atomic origin main "$tag"
gh release create "$tag" "$dmg" --verify-tag --latest \
    --title "EasyRec $version" --notes-file release-notes.md
gh release view "$tag" --json url,assets --jq '.url, (.assets[] | [.name, .state, .url])'
```

Confirm the asset is uploaded, both README links download it and **General → Check for Updates** reports the published version.
