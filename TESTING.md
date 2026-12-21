# Validation for 3.4.7

Built on Apple silicon using Swift 6.4.4 and the macOS 26 SDK. The packaged binary lists 81 unique feature IDs with `--list-features`. The ZIP passed SHA-256 verification, the extracted bundle passed deep signature validation, and a clean temporary installation succeeded. A second install correctly stopped before replacing the first. Homebrew parsed the cask and its SHA-256 matched the ZIP.

On a clean GitHub-hosted macOS 26 runner, [the installer job](https://github.com/tanzid356/Mac-Utility-Helper/actions/runs/50856095407) verified the ZIP, created a native HFS+ image, mounted it read-only, checked the Applications link and verified the app with `codesign --verify --deep --strict`. The runner installed the public Homebrew cask, confirmed its executable was byte-for-byte identical to the one in the DMG and uninstalled the cask. This checks packaging and installation. Apple notarization, first launch from Finder and interactive feature permissions remain unverified.

The following 17 suites passed 29,079 checks together.

```sh
./build.sh --test-suite=settings --test-suite=features --test-suite=window-layout --test-suite=metrics --test-suite=keyboard --test-suite=audio-priority --test-suite=scratchpad --test-suite=linear-scroll --test-suite=quit-protection --test-suite=scroll-speed --test-suite=command-bar --test-suite=keep-awake --test-suite=emoji --test-suite=wallpaper --test-suite=speaker-volume --test-suite=software-dimming --test-suite=shortcut-clearing
```

Separate tests for installation isolation, Finder extension removal, preference cleanup and Spaces cleanup passed. The full upstream suite has not been certified. The clipboard and notch fixtures stopped at nil values. The mixer, window switcher, Dock, media layout, modifier scrolling, Finder volume and file type fixtures reported failures. An independent private pasteboard probe failed to write and read, and the test environment lacked several macOS UI services. These findings need a normal desktop session before drawing conclusions about live behavior. No user permissions were granted and the hardware functions have not been verified on a live desktop.

For manual testing, quit other shortcut handlers. Start with Settings → Features and enable one group at a time. Test switching and snapping with two disposable windows. Copy two harmless text samples, test history and then clear it. Test mixer volume at low levels with two audio sources. Review privacy prompts before trying screen captures or notifications. On fanless models skip fan controls.

