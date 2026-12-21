<div align="center">
  <img src="Resources/Brand/AppIcon-Default.png" alt="Mac Utility Helper icon" width="124">
  <h1>Mac Utility Helper</h1>
  <p>Switch windows, adjust sound per app and capture your screen from the Mac menu bar.</p>
  <p>
    <a href="https://github.com/tanzid356/Mac-Utility-Helper/releases/tag/v3.4.7-beta.1"><img alt="3.4.7 Beta 1" src="https://img.shields.io/badge/3.4.7-Beta%201-087E83?style=flat-square"></a>
    <img alt="macOS 14 and later on Apple silicon" src="https://img.shields.io/badge/macOS%2014%2B-Apple%20silicon-152B49?style=flat-square">
    <a href="LICENSE"><img alt="GPL 3.0 or later" src="https://img.shields.io/badge/license-GPL--3.0%2B-435C76?style=flat-square"></a>
  </p>
  <p>
    <a href="https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/Mac-Utility-Helper-3.4.7.dmg"><strong>Download DMG</strong></a>
    &nbsp; · &nbsp; <a href="#homebrew">Homebrew</a>
    &nbsp; · &nbsp; <a href="https://github.com/tanzid356/Mac-Utility-Helper/releases/tag/v3.4.7-beta.1">Release notes &amp; ZIP</a>
    &nbsp; · &nbsp; <a href="TESTING.md">Test results</a>
  </p>
</div>

**Mac Utility Helper** brings 81 optional tools together in one native Swift app. Start with the ones you use most and leave the rest off. This independent fork of [Vorssaint 3.4.7](https://github.com/vorssaint/vorssaint-utils/releases/tag/v3.4.7) has its own icon, app identifier, settings and distribution.

> [!IMPORTANT]
> **Beta 1** is ad-hoc signed and has no Apple notarization. macOS may block the downloaded app. You can [build from source](#build-from-source) without changing your Mac’s security settings. Some clipboard, window, drag-and-drop and Dynamic Island tests remain unresolved. See [testing and limitations](TESTING.md).

## Install

1. Open the [disk image](https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/Mac-Utility-Helper-3.4.7.dmg), drag **Mac Utility Helper** to **Applications**, and eject the image.
2. Quit any other utility that handles the same shortcuts. Open the app and click the **M** icon in the menu bar.
3. Open **Settings → Features**. Enable a tool and grant the permissions it needs. Start with **Window Layout** to arrange two windows side by side or **Keep Awake** for a long download.

### Homebrew

This project provides a custom tap. Choose one installation method.

```sh
brew tap tanzid356/helper https://github.com/tanzid356/Mac-Utility-Helper.git
brew install --cask tanzid356/helper/mac-utility-helper
```

For a future version, run `brew upgrade --cask tanzid356/helper/mac-utility-helper`. To remove the Homebrew copy, run `brew uninstall --cask tanzid356/helper/mac-utility-helper`.

<details>
<summary>Verify the installer before opening it</summary>

Download the [checksum list](https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/SHA256SUMS) alongside the disk image, then run this in the download folder.

```sh
grep '  Mac-Utility-Helper-3.4.7.dmg$' SHA256SUMS | shasum -a 256 -c -
```

The command should report `OK`. A matching checksum confirms file integrity. Apple notarization is a separate process.

</details>

## Explore the tools

| Section | What you can do |
| --- | --- |
| Windows & Dock | Preview open windows, switch apps, snap layouts and adjust Dock clicks. |
| Mouse & keyboard | Adjust scroll speed, map side buttons and expand text snippets. |
| Clipboard & files | Search local clipboard history, paste plain text and hold files on the Shelf. |
| Audio | Set separate volume levels, prioritize output devices or mute the microphone. |
| Energy & displays | Keep the Mac awake, adjust display brightness and manage Bluetooth during sleep. |
| Tools | Extract text from a screenshot, annotate captures, record video or open a scratchpad. |
| Dynamic Island | Follow timers, playback, calendar events and downloads above your workspace. |
| System monitor | Inspect memory pressure, processor load, disk usage and network activity. |

See the complete [feature catalog](Sources/MacUtilityHelper/Core/FeatureCatalog.swift). Per-app volume requires macOS 14.4 or later. Fan controls require supported hardware and a certificate-signed helper. Some tools depend on display capabilities or macOS permissions.

<details>
<summary>Preview Dynamic Island</summary>

<p align="center"><img src="Resources/Gifs/highlights-notch.gif" width="480" alt="Upstream demonstration of the optional Dynamic Island panel"></p>

This bundled demonstration comes from the upstream project. Some interface details differ in this fork.

</details>

## Build from source

Use an Apple silicon Mac with the Xcode Command Line Tools. The tested configuration used Swift 6.4.4 and the macOS 26 SDK.

```sh
git clone https://github.com/tanzid356/Mac-Utility-Helper.git
cd Mac-Utility-Helper
./build.sh
open "build/stage/Mac Utility Helper.app"
```

To use an existing signing certificate you own, set `MUH_SIGN_IDENTITY` before building. For local packaging run `./Tools/package.sh` followed by `./Tools/make-dmg.sh`. The build does not create a signing certificate.

## Privacy and support

Clipboard history and screen capture can include sensitive information. Enable only the features you need. Temporary sharing links upload selected files to the upstream service at `screenshots.vorssaint.com`. Optional feedback also uses that service. Other features such as lyrics, package updates and speed tests contact their respective providers.

[Report a bug](https://github.com/tanzid356/Mac-Utility-Helper/issues/new/choose) · [Contribute](CONTRIBUTING.md) · [Report a security concern](SECURITY.md)

Maintained by [Tanzid Rahman](https://github.com/tanzid356). Credit for the original utilities goes to the [Vorssaint developers and contributors](https://github.com/vorssaint/vorssaint-utils). Distributed under [GPL-3.0-or-later](LICENSE). See [notices](NOTICE.md) and [trademarks](TRADEMARKS.md).
