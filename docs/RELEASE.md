## Mac Utility Helper 3.4.7 · Beta 1

The first public preview of an independent fork of Vorssaint 3.4.7 for Apple silicon Macs running macOS 14 or later. This build has its own app identity, settings, menu bar icon and installation path. The app reports version 3.4.7. The release tag identifies the first beta of this fork.

**Start with the DMG.** Drag Mac Utility Helper into Applications, eject the image and open the M icon in the menu bar. Choose Settings → Features to enable individual tools. Quit other utilities that use the same shortcuts.

| Download | Use |
| --- | --- |
| [DMG installer](https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/Mac-Utility-Helper-3.4.7.dmg) | Drag the app to Applications. |
| [App ZIP](https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/Mac-Utility-Helper-3.4.7.zip) | Extract the app manually. |
| [SHA256SUMS](https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/SHA256SUMS) | Check installer integrity. |

### Before installing

- This beta is ad-hoc signed and lacks Apple notarization. macOS may block downloaded copies. [Build from source](https://github.com/tanzid356/Mac-Utility-Helper/tree/v3.4.7-beta.1#build-from-source) if needed.
- The app lists 81 feature entries. The selected 17 suites passed 29,079 checks. Some clipboard, window, drag-and-drop, Finder and Dynamic Island tests remain unresolved. [Review the test results](https://github.com/tanzid356/Mac-Utility-Helper/blob/v3.4.7-beta.1/TESTING.md).
- Per-app volume requires macOS 14.4+. Protected fan control requires compatible hardware and a certificate-signed helper.
- The DMG checksum and its 77 files and Applications link were verified offline. An interactive Finder mount and the online Homebrew installation still need desktop testing.

Based on [Vorssaint](https://github.com/vorssaint/vorssaint-utils/tree/2ae34b78335ac67be9c3488a503aab13477e8551), distributed under GPL-3.0-or-later. Maintained independently by [Tanzid Rahman](https://github.com/tanzid356).
