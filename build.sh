#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Vorssaint
# Modified for Mac Utility Helper, 2026-12-21. See NOTICE.md.

# Builds Mac Utility Helper, assembles the .app bundle, signs it and (with --install)
# installs it into /Applications.
#
# The bundle is staged in a temporary directory outside ~/Documents: folders synced
# by File Provider gain xattrs (com.apple.provenance etc.) that invalidate codesign.
set -euo pipefail
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/build/objects/module-cache}"

# The icon catalog and the bundle are staged in temp dirs; sweep both however
# the script ends.
ICON_TMP=""
STAGE_TMP=""

cleanup() {
    [[ -n "$ICON_TMP" ]] && rm -rf "$ICON_TMP"
    [[ -n "$STAGE_TMP" ]] && rm -rf "$STAGE_TMP"
    return 0
}
trap cleanup EXIT
# zsh runs the EXIT trap when the script is hung up, but not when it is
# interrupted or terminated; route those through exit so a Ctrl-C partway
# into the build sweeps like any other ending.
trap 'exit 1' INT TERM HUP

# Flags: --dev builds the local-only "Mac Utility Helper (Developer)" variant (its own
# bundle id, so it coexists with the official app); --install puts it in /Applications.
DEV=0
INSTALL=0
TEST=0
TEST_ARGS=()
for arg in "$@"; do
    case "$arg" in
        --dev)     DEV=1 ;;
        --install) INSTALL=1 ;;
        --test)    TEST=1 ;;
        --test-suite=*) TEST=1; TEST_ARGS+=("--suite=${arg#*=}") ;;
        --list-tests) TEST=1; TEST_ARGS+=(--list) ;;
    esac
done

if (( DEV )); then
    APP_NAME="Mac Utility Helper (Developer)"
    EXECUTABLE="MacUtilityHelperDeveloper"
    APP_BUNDLE_ID="io.github.tanzid356.macutilityhelper.dev"
    BUILD_VARIANT_FLAGS=(-D VORSSAINT_DEVELOPMENT)
    APP_OPTIMIZATION_FLAGS=(-Onone)
    BUILD_CONFIGURATION="debug"
else
    APP_NAME="Mac Utility Helper"
    EXECUTABLE="MacUtilityHelper"
    APP_BUNDLE_ID="io.github.tanzid356.macutilityhelper"
    BUILD_VARIANT_FLAGS=()
    APP_OPTIMIZATION_FLAGS=(-O)
    BUILD_CONFIGURATION="release"
fi
FAN_HELPER_ID="$APP_BUNDLE_ID.fan-control"
# Now Playing is read through /usr/bin/perl loading this library; see
# Sources/NowPlayingAdapter. Staged under Contents/Frameworks, signed on its own.
NOW_PLAYING_ADAPTER_ID="$APP_BUNDLE_ID.now-playing"
NOW_PLAYING_ADAPTER="libMacUtilityHelperNowPlaying.dylib"
TARGET="arm64-apple-macosx14.0"
ENTITLEMENTS="Resources/MacUtilityHelper.entitlements"


developer_id_identity() { return 0; }
legacy_identity_installed() { [[ -n "${MUH_SIGN_IDENTITY:-}" ]]; }
LEGACY_IDENTITY="${MUH_SIGN_IDENTITY:-}"
# Local builds never create certificates or modify the keychain.
codesign_with_timestamp_retry() {
    local attempt
    for attempt in 1 2 3; do
        if /usr/bin/codesign "$@"; then
            return 0
        fi
        if (( attempt < 3 )); then
            echo "  Developer ID signing failed; retrying ($((attempt + 1))/3)"
            sleep "$attempt"
        fi
    done
    return 1
}

write_swift_output_file_map() {
    local output_file="$1"
    local object_dir="$2"
    shift 2
    local source artifact

    {
        print -r -- "{"
        print -r -- "  \"\": {"
        print -r -- "    \"swift-dependencies\": \"$object_dir/master.swiftdeps\""
        print -r -- "  }"
        for source in "$@"; do
            artifact="${source//\//__}"
            artifact="${artifact%.swift}"
            print -r -- ","
            print -r -- "  \"$source\": {"
            print -r -- "    \"object\": \"$object_dir/$artifact.o\","
            print -r -- "    \"swift-dependencies\": \"$object_dir/$artifact.swiftdeps\""
            print -r -- "  }"
        done
        print -r -- "}"
    } > "$output_file"
}

sign_finder_new_file_extension() {
    local extension="$1/Contents/PlugIns/MacUtilityHelperFinderNewFile.appex"
    local identity="$2"
    [[ -d "$extension" ]] || return 0
    local options=(--force --strip-disallowed-xattrs
        --entitlements "$extension/Contents/Resources/Signing.entitlements" --sign "$identity")
    if [[ "${3:-0}" == "1" ]]; then
        codesign_with_timestamp_retry "${options[@]}" --options runtime --timestamp "$extension"
    else
        /usr/bin/codesign "${options[@]}" "$extension"
    fi
    /usr/bin/codesign --verify --strict "$extension"
}

finalize_installed_bundle_after_child() {
    local bundle="$1"
    local helper="$bundle/Contents/Library/LaunchServices/$FAN_HELPER_ID"
    local adapter="$bundle/Contents/Frameworks/$NOW_PLAYING_ADAPTER"
    local devid
    devid="$(developer_id_identity)"

    echo "▸ Finalizing installed signature…"
    sleep 3
    if [[ -n "$devid" ]]; then
        sign_finder_new_file_extension "$bundle" "$devid" 1
        [[ -f "$helper" ]] && codesign_with_timestamp_retry --force --strip-disallowed-xattrs \
            --options runtime --timestamp --identifier "$FAN_HELPER_ID" --sign "$devid" "$helper"
        [[ -f "$adapter" ]] && codesign_with_timestamp_retry --force --strip-disallowed-xattrs \
            --options runtime --timestamp --identifier "$NOW_PLAYING_ADAPTER_ID" --sign "$devid" "$adapter"
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --entitlements "$bundle/Contents/Resources/Signing.entitlements" --sign "$devid" "$bundle"
    elif legacy_identity_installed; then
        sign_finder_new_file_extension "$bundle" "$LEGACY_IDENTITY"
        [[ -f "$helper" ]] && /usr/bin/codesign --force --strip-disallowed-xattrs \
            --identifier "$FAN_HELPER_ID" --sign "$LEGACY_IDENTITY" "$helper"
        [[ -f "$adapter" ]] && /usr/bin/codesign --force --strip-disallowed-xattrs \
            --identifier "$NOW_PLAYING_ADAPTER_ID" --sign "$LEGACY_IDENTITY" "$adapter"
        /usr/bin/codesign --force --strip-disallowed-xattrs --sign "$LEGACY_IDENTITY" "$bundle"
    else
        sign_finder_new_file_extension "$bundle" -
        [[ -f "$helper" ]] && /usr/bin/codesign --force --strip-disallowed-xattrs \
            --identifier "$FAN_HELPER_ID" --sign - "$helper"
        [[ -f "$adapter" ]] && /usr/bin/codesign --force --strip-disallowed-xattrs \
            --identifier "$NOW_PLAYING_ADAPTER_ID" --sign - "$adapter"
        /usr/bin/codesign --force --strip-disallowed-xattrs --sign - "$bundle"
    fi
    [[ -f "$helper" ]] && /usr/bin/codesign --verify --strict "$helper"
    [[ -f "$adapter" ]] && /usr/bin/codesign --verify --strict "$adapter"
    /usr/bin/codesign --verify --deep --strict "$bundle"
    echo "✓ Signature ready: $bundle"
}

if (( INSTALL && ! TEST )) && [[ "${VORSSAINT_INSTALL_CHILD:-0}" != "1" ]]; then
    VORSSAINT_INSTALL_CHILD=1 "$0" "$@"
    child_status=$?
    if (( child_status != 0 )); then
        exit "$child_status"
    fi
    finalize_installed_bundle_after_child "/Applications/$APP_NAME.app"
    exit 0
fi

# Prefer the macOS 26 SDK when present: the 27 SDK turns SwiftUI property wrappers
# into macros (SwiftUIMacros plugin) that the Command Line Tools cannot load yet.
PINNED_SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk"
if [[ -n "${DEVELOPER_DIR:-}" ]]; then
    SDK="$(xcrun --show-sdk-path)"
elif [[ -d "$PINNED_SDK" ]]; then
    SDK="$PINNED_SDK"
else
    SDK="$(xcrun --show-sdk-path)"
fi
SDK_COMPAT_FLAGS=()
VM_STATISTICS_COMPAT_FLAGS=(-I Sources/VMStatisticsCompat)
HID_EVENT_SYSTEM_FLAGS=(-I Sources/HIDEventSystem)
CORE_AUDIO_TAP_FLAGS=(-I Sources/CoreAudioTapCompat)
GIF_CODEC_FLAGS=(-I Sources/RecorderGIFCodec)
GIF_CODEC_OBJECTS=(build/objects/recorder-gif-codec-$TEST/RecorderGIFCodec.o
                   build/objects/recorder-gif-codec-$TEST/cgif_raw.o)
if [[ "$SDK" == "$PINNED_SDK" ]]; then
    # Swift 6.4 can read the SDK 26 interfaces when given their compiler version.
    SDK_COMPAT_FLAGS=(-Xfrontend -interface-compiler-version -Xfrontend 6.3.2)
fi

# The defaults migrations under test need a real UserDefaults suite, and every
# suite leaves an empty plist in ~/Library/Preferences. The tests already clear
# the domains, but cfprefsd writes the emptied file back out around the time the
# process that owned it exits, so only a caller that outlives the run can remove
# them. `PreferenceNamespaceTests` scans every compiled Swift test file against
# these namespaces, which keeps this sweep complete without a second list.
discard_test_preferences() {
    local preferences="${1:-$HOME/Library/Preferences}" name attempt
    local survivors=0 quiet_passes=0
    # cfprefsd can recreate an emptied domain after the first removal. Require
    # two quiet checks, but keep a hard limit so persistent failures still fail CI.
    for attempt in {1..10}; do
        for name in "vorss.tests." "io.github.tanzid356.macutilityhelper.tests."; do
            rm -f "$preferences"/$name*.plist(N)
        done
        rm -f "$preferences/metrics-tests.plist"
        sleep 0.2
        survivors=$(find "$preferences" -maxdepth 1 \
            \( -name "vorss.tests.*.plist" -o -name "io.github.tanzid356.macutilityhelper.tests.*.plist" \
               -o -name "metrics-tests.plist" \) 2>/dev/null | wc -l | tr -d ' ')
        if [[ "$survivors" == "0" ]]; then
            quiet_passes=$((quiet_passes + 1))
            if (( quiet_passes == 2 )); then return 0; fi
        else
            quiet_passes=0
        fi
    done
    echo "✗ test preferences did not settle in $preferences ($survivors remaining)" >&2
    return 1
}

# Standalone automated tests: pure contracts plus isolated disk, subprocess,
# keyboard-data and media fixtures. No application windows or device capture.
mkdir -p build/objects/recorder-gif-codec-$TEST
xcrun clang -O3 -std=c99 -target "$TARGET" -isysroot "$SDK" \
    -c Sources/RecorderGIFCodec/RecorderGIFCodec.c -o "$GIF_CODEC_OBJECTS[1]"
xcrun clang -O3 -std=c99 -target "$TARGET" -isysroot "$SDK" \
    -c Sources/RecorderGIFCodec/vendor/cgif/cgif_raw.c -o "$GIF_CODEC_OBJECTS[2]"

if (( TEST )); then
    python3 Tests/generate_sources.py
    TEST_OBJECT_DIR="build/objects/tests"
    mkdir -p "$TEST_OBJECT_DIR"
    TEST_SOURCES=(
        Sources/MacUtilityHelper/Services/Media/MediaSupport.swift
        Sources/MacUtilityHelper/Services/EventTapSupport.swift
        Sources/MacUtilityHelper/Services/MainThreadGate.swift
        Sources/MacUtilityHelper/Services/MainHandledTap.swift
        Sources/MacUtilityHelper/Services/EventTap.swift
        Sources/MacUtilityHelper/Core/QuitProtectionSupport.swift
        Sources/MacUtilityHelper/Core/QuitProtectionStrings.swift
        Sources/MacUtilityHelper/Core/CalendarPermissionReader.swift
        Sources/MacUtilityHelper/Core/Defaults.swift
        Sources/MacUtilityHelper/Core/DefaultsChangeObserver.swift
        Sources/MacUtilityHelper/Core/NotchStrings.swift
        Sources/MacUtilityHelper/Core/NotchTourStrings.swift
        Sources/MacUtilityHelper/Core/NotchEditorStrings.swift
        Sources/MacUtilityHelper/UI/Settings/NotchSettingsTabRow.swift
        Sources/MacUtilityHelper/Core/NotchActivityStrings.swift
        Sources/MacUtilityHelper/Services/Notch/NotchTimerSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchAppFullscreen.swift
        Sources/MacUtilityHelper/Services/Notch/NotchTimerAlert.swift
        Sources/MacUtilityHelper/UI/Notch/NotchIslandAlert.swift
        Sources/MacUtilityHelper/Services/Notch/NotchAccessorySupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchAccessoryConnectionMonitor.swift
        Sources/MacUtilityHelper/Services/QuickTools/CameraPreviewSupport.swift
        Sources/MacUtilityHelper/Core/NotchMusicExtrasStrings.swift
        Sources/MacUtilityHelper/Core/NotchClipboardSizeStrings.swift
        Sources/MacUtilityHelper/Services/Notch/NotchLyricsSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchQueueSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchPreferredPlayer.swift
        Sources/MacUtilityHelper/Core/NotchFilesStrings.swift
        Sources/MacUtilityHelper/Core/NotchWatchStrings.swift
        Sources/MacUtilityHelper/Services/Notch/NotchWatchSupport.swift
        Sources/MacUtilityHelper/Core/NotchMascotStrings.swift
        Sources/MacUtilityHelper/Services/Notch/NotchMascotSupport.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarDropletMotion.swift
        Sources/MacUtilityHelper/Services/Notch/NotchFileToolsSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchDownloadSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchDownloadProgressObserver.swift
        Sources/MacUtilityHelper/Core/NotchCalendarStrings.swift
        Sources/MacUtilityHelper/Core/NotchNotificationStrings.swift
        Sources/MacUtilityHelper/Core/NotchGestureStrings.swift
        Sources/MacUtilityHelper/Core/NotchAgentStrings.swift
        Sources/MacUtilityHelper/Core/CodexAccountStrings.swift
        Sources/MacUtilityHelper/Core/ClaudeAccountStrings.swift
        Sources/MacUtilityHelper/Services/Notch/NotchAgentSupport.swift
        Sources/MacUtilityHelper/Core/NotchLockScreenStrings.swift
        Sources/MacUtilityHelper/Services/Notch/NotchLockScreenSupport.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentUsageModels.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentPricing.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentLogObject.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentLogParser.swift
        Sources/MacUtilityHelper/Services/AgentUsage/Harness/AgentHarnessReader.swift
        Sources/MacUtilityHelper/Services/AgentUsage/Harness/ClaudeReader.swift
        Sources/MacUtilityHelper/Services/AgentUsage/Harness/CodexReader.swift
        Sources/MacUtilityHelper/Services/AgentUsage/Harness/OpenCodeReader.swift
        Sources/MacUtilityHelper/Services/AgentUsage/Harness/CopilotReader.swift
        Sources/MacUtilityHelper/Services/AgentUsage/Harness/CursorReader.swift
        Sources/MacUtilityHelper/Services/AgentUsage/Harness/CursorTranscriptAccess.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentUsageSummary.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentUsageStore.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentUsageArchive.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentClaudeAppUsage.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentCLIConversation.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentClaudeServer.swift
        Sources/MacUtilityHelper/Services/AgentUsage/ClaudeAccountProfile.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentCodexServer.swift
        Sources/MacUtilityHelper/Services/AgentUsage/CodexAccountLimits.swift
        Sources/MacUtilityHelper/Services/AgentUsage/CodexProfileLimitsService.swift
        Sources/MacUtilityHelper/Services/AgentUsage/AgentOpenCodeReader.swift
        Sources/MacUtilityHelper/Services/Notch/NotchGestureSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchSectionPaging.swift
        Sources/MacUtilityHelper/Services/Notch/NotchSliderEditing.swift
        Sources/MacUtilityHelper/Services/Notch/NotchNotificationSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchNotificationReaderCore.swift
        Sources/MacUtilityHelper/Services/Notch/NotchCalendarSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchKeepAwakeSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchMenuBarSpace.swift
        Sources/MacUtilityHelper/Services/Notch/NotchAudioLevelSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchVolumeKeyGate.swift
        Sources/MacUtilityHelper/Services/Notch/NotchMusicSupport.swift
        Sources/MacUtilityHelper/UI/Notch/NotchDecorativeClock.swift
        Sources/MacUtilityHelper/Services/Notch/NotchBrowserArtworkSupport.swift
        Sources/MacUtilityHelper/UI/Notch/NotchEqualizerBars.swift
        Sources/MacUtilityHelper/UI/Notch/NotchScrollEdgeFade.swift
        Sources/MacUtilityHelper/UI/Notch/NotchAgentComponents.swift
        Sources/MacUtilityHelper/UI/Notch/NotchAgentAnimationView.swift
        Sources/MacUtilityHelper/UI/WindowVisibilityReader.swift
        Sources/MacUtilityHelper/Services/Notch/NotchMusicAutomationSupport.swift
        Sources/MacUtilityHelper/Services/Notch/NotchMusicAutomation.swift
        Sources/MacUtilityHelper/Services/Notch/NotchPlaybackSource.swift
        Sources/MacUtilityHelper/Services/Notch/NotchPlaybackCommand.swift
        Sources/MacUtilityHelper/Services/Notch/NotchMusicCommandWriter.swift
        Sources/MacUtilityHelper/Core/FeatureCatalog.swift
        Sources/MacUtilityHelper/Core/FeaturePresets.swift
        Sources/MacUtilityHelper/Core/FeatureHubStrings.swift
        Sources/MacUtilityHelper/Core/MixerScreenSharingStrings.swift
        Sources/MacUtilityHelper/Core/ShortcutSettingsStrings.swift
        Sources/MacUtilityHelper/Core/SwitcherShortcutStrings.swift
        Sources/MacUtilityHelper/Core/SettingsBackupSupport.swift
        Sources/MacUtilityHelper/Core/BackupStrings.swift
        Sources/MacUtilityHelper/Core/SnippetStrings.swift
        Sources/MacUtilityHelper/Core/AlertSoundStrings.swift
        Sources/MacUtilityHelper/Core/BrightnessStrings.swift
        Sources/MacUtilityHelper/Core/MediaImageStrings.swift
        Sources/MacUtilityHelper/Core/QuickToggleStrings.swift
        Sources/MacUtilityHelper/Core/ScreenshotStrings.swift
        Sources/MacUtilityHelper/Core/RecentCaptureStrings.swift
        Sources/MacUtilityHelper/Core/RecorderStrings.swift
        Sources/MacUtilityHelper/Core/RecorderShareStrings.swift
        Sources/MacUtilityHelper/Core/CameraPreviewStrings.swift
        Sources/MacUtilityHelper/Core/WallpaperStrings.swift
        Sources/MacUtilityHelper/Services/Wallpaper/WallpaperSupport.swift
        Sources/MacUtilityHelper/UI/MenuPanel/WallpaperThumbnailView.swift
        Sources/MacUtilityHelper/Core/ScratchpadStrings.swift
        Sources/MacUtilityHelper/Core/FinderRenameStrings.swift
        Sources/MacUtilityHelper/Core/FinderNewFileStrings.swift
        Sources/MacUtilityHelper/Core/FinderNewFileSupport.swift
        Sources/FinderNewFileExtension/FinderNewFileExtension.swift
        Sources/MacUtilityHelper/Services/Finder/FinderNewFileCreator.swift
        Sources/MacUtilityHelper/Core/CommandBarStrings.swift
        Sources/MacUtilityHelper/Core/FeedbackStrings.swift
        Sources/MacUtilityHelper/Core/RadialMenuStrings.swift
        Sources/MacUtilityHelper/Core/MenuBarAppearanceStrings.swift
        Sources/MacUtilityHelper/Core/AppAppearance.swift
        Sources/MacUtilityHelper/Core/AppearanceStrings.swift
        Sources/MacUtilityHelper/Core/GeneralSettingsStrings.swift
        Sources/MacUtilityHelper/Core/SettingsPageStrings.swift
        Sources/MacUtilityHelper/Core/BatteryTimeStrings.swift
        Sources/MacUtilityHelper/Core/CPUCoreStrings.swift
        Sources/MacUtilityHelper/Core/MonitorLayoutStrings.swift
        Sources/MacUtilityHelper/Core/KeepAwakeStrings.swift
        Sources/MacUtilityHelper/Core/BluetoothSleepStrings.swift
        Sources/MacUtilityHelper/Core/PermissionGuideStrings.swift
        Sources/MacUtilityHelper/Core/PermissionSupport.swift
        Sources/MacUtilityHelper/Core/FanControlStrings.swift
        Sources/MacUtilityHelper/Core/ConnectedDevicesStrings.swift
        Sources/MacUtilityHelper/Services/FanControl/FanControlSupport.swift
        Sources/MacUtilityHelper/Services/FanControl/FanControlResumeSupport.swift
        Sources/MacUtilityHelper/Services/Snippets/TextSnippetSupport.swift
        Sources/MacUtilityHelper/Services/RadialMenu/RadialMenuSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScratchpadSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScratchpadStore.swift
        Sources/MacUtilityHelper/Services/KillProcess/KillProcessSupport.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderSupport.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderSampleTiming.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderWriter.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderCaptureEngine.swift
        Sources/MacUtilityHelper/Core/RecorderExportStrings.swift
        Sources/MacUtilityHelper/Core/RecorderExportFormatStrings.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderComposer.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderComposerPlan.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderCursorSprite.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderTextRenderer.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderImageRenderer.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderExporter.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderGIFClipboard.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderGIFWriter.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderFastGIFWriter.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderGIFWorkspace.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderComposition.swift
        Sources/MacUtilityHelper/Services/Recorder/RecordingSharingSupport.swift
        Sources/MacUtilityHelper/Services/PrivateFileStore.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderTakeStore.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderPresetImageStore.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderMotion.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderPointerTrack.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderTypingTrack.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderTimeline.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderTextOverlay.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderImageOverlay.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderBlurRegion.swift
        Sources/MacUtilityHelper/Services/Recorder/RecorderEditDocument.swift
        Sources/MacUtilityHelper/Core/AppInfo.swift
        Sources/MacUtilityHelper/Core/GlobalShortcut.swift
        Sources/MacUtilityHelper/Core/SymbolicHotKeys.swift
        Sources/MacUtilityHelper/Services/SystemShortcutTakeoverSupport.swift
        Sources/MacUtilityHelper/Core/Localization.swift
        Sources/MacUtilityHelper/Core/Localizations/Strings+*.swift
        Sources/MacUtilityHelper/Core/FeatureStrings.swift
        Sources/MacUtilityHelper/Core/KillProcessStrings.swift
        Sources/MacUtilityHelper/Core/PortManagerStrings.swift
        Sources/MacUtilityHelper/Core/WhatsAppDownloadStrings.swift
        Sources/MacUtilityHelper/Core/WhatsAppOrganizerStrings.swift
        Sources/MacUtilityHelper/Core/ReleaseNotes.swift
        Sources/MacUtilityHelper/Core/ReleaseDigest.swift
        Sources/MacUtilityHelper/Core/ReleaseChangeAliases.swift
        Sources/MacUtilityHelper/Core/WhatsNewStrings.swift
        Sources/MacUtilityHelper/Core/URLCleaning.swift
        Sources/MacUtilityHelper/Services/URLCleanerLinkMetadata.swift
        Sources/MacUtilityHelper/Services/GeneralPasteboardAccess.swift
        Sources/MacUtilityHelper/Services/Clipboard/ClipboardHistoryWrite.swift
        Sources/MacUtilityHelper/Services/Audio/AirPlayRouteManager.swift
        Sources/MacUtilityHelper/Services/Audio/MixerRoutingSupport.swift
        Sources/MacUtilityHelper/Services/Audio/MusicLaunchSupport.swift
        Sources/MacUtilityHelper/Services/Bluetooth/BluetoothSleepSupport.swift
        Sources/MacUtilityHelper/UI/MenuPanel/MixerPercentNativeTextField.swift
        Sources/MacUtilityHelper/UI/MenuPanel/MixerAppDragSource.swift
        Sources/MacUtilityHelper/Services/Audio/BoostLimiter.swift
        Sources/MacUtilityHelper/Services/Audio/MixerRender.swift
        Sources/MacUtilityHelper/Services/Audio/PreciseVolumeRollerSupport.swift
        Sources/MacUtilityHelper/Services/DockPreview/DockPreviewSupport.swift
        Sources/MacUtilityHelper/Services/DockPreview/DockAutohideHold.swift
        Sources/MacUtilityHelper/Services/SpacesOrder/SpacesOrderHold.swift
        Sources/MacUtilityHelper/Services/Homebrew/HomebrewSupport.swift
        Sources/MacUtilityHelper/Services/Homebrew/HomebrewEnvironment.swift
        Sources/MacUtilityHelper/Services/Homebrew/HomebrewManager.swift
        Sources/MacUtilityHelper/UI/MenuPanel/PanelHomebrewFilterPicker.swift
        Sources/MacUtilityHelper/UI/HomebrewOperationStatusView.swift
        Sources/MacUtilityHelper/Services/AppUpdates/AppUpdatesSupport.swift
        Sources/MacUtilityHelper/Services/AppUpdates/AppUpdateFeedSupport.swift
        Sources/MacUtilityHelper/Core/AppUpdateStrings.swift
        Sources/MacUtilityHelper/Core/DiskImageInstallerStrings.swift
        Sources/MacUtilityHelper/Services/DiskImageInstaller/DiskImageInstallerSupport.swift
        Sources/MacUtilityHelper/UI/NonModalAlert.swift
        Sources/MacUtilityHelper/Services/Clipboard/ClipboardHistorySupport.swift
        Sources/MacUtilityHelper/Services/ThumbnailCache.swift
        Sources/MacUtilityHelper/Core/ColorValue.swift
        Sources/MacUtilityHelper/Services/Clipboard/ClipboardAutoClearSupport.swift
        Sources/MacUtilityHelper/Services/AutoQuit/AutoQuitSupport.swift
        Sources/MacUtilityHelper/Core/AutoQuitDockAppsStrings.swift
        Sources/MacUtilityHelper/Services/Shelf/ShelfSupport.swift
        Sources/MacUtilityHelper/Services/Shelf/ShelfFilePromiseTransfer.swift
        Sources/MacUtilityHelper/Core/ShelfPromiseDeliveryStrings.swift
        Sources/MacUtilityHelper/Services/Finder/FinderRenameSupport.swift
        Sources/MacUtilityHelper/Services/Update/UpdateInstallerSupport.swift
        Sources/MacUtilityHelper/Services/Update/UpdateServiceSupport.swift
        Sources/MacUtilityHelper/Services/InstalledApps.swift
        Sources/MacUtilityHelper/Services/LaunchAtLoginSupport.swift
        Sources/MacUtilityHelper/UI/Settings/SettingsSearchSupport.swift
        Sources/MacUtilityHelper/UI/Settings/SettingsSidebarSupport.swift
        Sources/MacUtilityHelper/UI/Settings/FeatureVisibilitySupport.swift
        Sources/MacUtilityHelper/UI/Onboarding/WhatsNewSupport.swift
        Sources/MacUtilityHelper/UI/Settings/SettingsWindow.swift
        Sources/MacUtilityHelper/Core/SettingsNavigationStrings.swift
        Sources/MacUtilityHelper/App/MenuBarSpacingSupport.swift
        Sources/MacUtilityHelper/App/MenuBarAllowanceSupport.swift
        Sources/MacUtilityHelper/App/ReopenRequestSupport.swift
        Sources/MacUtilityHelper/App/StatusItemAnchorSupport.swift
        Sources/MacUtilityHelper/Services/DockClick/DockClickSupport.swift
        Sources/MacUtilityHelper/Services/Finder/CutPasteProgressSupport.swift
        Sources/MacUtilityHelper/Services/Finder/CutPastePrivilegeSupport.swift
        Sources/MacUtilityHelper/Services/Finder/FinderCutPasteKeySupport.swift
        Sources/MacUtilityHelper/Services/Finder/FinderPasteImageSupport.swift
        Sources/MacUtilityHelper/Services/MiddleClick/MiddleClickSupport.swift
        Sources/MacUtilityHelper/Services/MouseNavigation/MouseNavigationSupport.swift
        Sources/MacUtilityHelper/Services/MouseNavigation/MouseNavigationKeys.swift
        Sources/MacUtilityHelper/Services/MouseButtons/MouseButtonShortcutSupport.swift
        Sources/MacUtilityHelper/Services/MouseButtons/MouseSpacesGestureSupport.swift
        Sources/MacUtilityHelper/Services/MouseClickDebounce/MouseClickDebounceSupport.swift
        Sources/MacUtilityHelper/Services/MouseExceptions/MouseAppExceptionSupport.swift
        Sources/MacUtilityHelper/Services/MouseExceptions/MouseAppExceptions.swift
        Sources/MacUtilityHelper/Services/WindowServerSupport.swift
        Sources/MacUtilityHelper/Services/WindowMaximizerSupport.swift
        Sources/MacUtilityHelper/Core/MouseButtonStrings.swift
        Sources/MacUtilityHelper/Core/MouseClickDebounceStrings.swift
        Sources/MacUtilityHelper/Core/MouseExceptionStrings.swift
        Sources/MacUtilityHelper/Core/ClipboardIgnoredAppsStrings.swift
        Sources/MacUtilityHelper/Core/ClipboardRetentionStrings.swift
        Sources/MacUtilityHelper/Core/WindowLayoutIgnoredAppsStrings.swift
        Sources/MacUtilityHelper/Services/WindowLayout/WindowLayoutIgnoredApps.swift
        Sources/MacUtilityHelper/Core/WindowPreviewExclusionStrings.swift
        Sources/MacUtilityHelper/Core/WindowMaximizerExclusionStrings.swift
        Sources/MacUtilityHelper/Core/DiskExclusionStrings.swift
        Sources/MacUtilityHelper/Core/SwitcherAppRulesStrings.swift
        Sources/MacUtilityHelper/Services/QuickTools/QuickToolsSupport.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarSupport.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarPreferences.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarUnitCatalog.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarExpressions.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarCalculator.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarColors.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarEmoji.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarLinks.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarDates.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarRowShortcuts.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarSystemSettingsSupport.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarFileSearchSupport.swift
        Sources/MacUtilityHelper/Services/CommandBar/CommandBarQueryMemory.swift
        Sources/MacUtilityHelper/Services/SpotlightNamesSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/MicMuteSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/QuickTogglesSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotCapturePolicy.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotCanvasSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotImageImport.swift
        Sources/MacUtilityHelper/Services/Media/MediaImageProcessing.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotImageFile.swift
        Sources/MacUtilityHelper/UI/Settings/ScreenCaptureToolPicker.swift
        Sources/MacUtilityHelper/UI/Settings/MonitorToken.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotRenderer.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotImageLayerRendering.swift
        Sources/MacUtilityHelper/Services/QuickTools/RecentCaptureStore.swift
        Sources/MacUtilityHelper/Services/QuickTools/ScreenshotSharingSupport.swift
        Sources/MacUtilityHelper/Services/QuickTools/WindowActivationPolicy.swift
        Sources/MacUtilityHelper/Services/KeyboardDebounce/KeyboardDebounceSupport.swift
        Sources/MacUtilityHelper/Services/SuperKey/SuperKeySupport.swift
        Sources/MacUtilityHelper/Services/SuperKey/SuperKeyMappingGuard.swift
        Sources/MacUtilityHelper/Core/SuperKeyStrings.swift
        Sources/MacUtilityHelper/Core/InputSourceSelection.swift
        Sources/MacUtilityHelper/Services/SessionActivity.swift
        Sources/MacUtilityHelper/Services/SessionActivitySupport.swift
        Sources/MacUtilityHelper/Services/EventTimestamp.swift
        Sources/MacUtilityHelper/Services/OwnKeyEvent.swift
        Sources/MacUtilityHelper/Services/ScrollWheelSupport.swift
        Sources/MacUtilityHelper/Services/HorizontalWheelScrolling.swift
        Sources/MacUtilityHelper/UI/DragSelectionWheel.swift
        Sources/MacUtilityHelper/Services/SmoothScrollSupport.swift
        Sources/MacUtilityHelper/Services/MouseAcceleration/MouseAccelerationSupport.swift
        Sources/MacUtilityHelper/Services/FocusFollowsMouse/FocusFollowsMouseSupport.swift
        Sources/MacUtilityHelper/Services/AssistiveKeyboard.swift
        Sources/MacUtilityHelper/Services/Switcher/SwitcherModels.swift
        Sources/MacUtilityHelper/Services/Switcher/WindowServerCaptureQueue.swift
        Sources/MacUtilityHelper/Services/Switcher/SwitcherSupport.swift
        Sources/MacUtilityHelper/Services/Switcher/SwitcherExclusiveFullscreenWatch.swift
        Sources/MacUtilityHelper/Services/Switcher/SpaceHopSupport.swift
        Sources/MacUtilityHelper/Services/Switcher/WindowUseOrder.swift
        Sources/MacUtilityHelper/Services/Switcher/SwitcherFocusBurst.swift
        Sources/MacUtilityHelper/Services/Switcher/WindowEnumeratorAccessibilityPrefetch.swift
        Sources/MacUtilityHelper/Services/Metrics/MetricFormat.swift
        Sources/MacUtilityHelper/Services/Metrics/VMStatisticsDecoder.swift
        Sources/MacUtilityHelper/Services/KeepAwakeAutomationSupport.swift
        Sources/MacUtilityHelper/Services/SudoersSupport.swift
        Sources/MacUtilityHelper/Services/Metrics/BatteryTimeSupport.swift
        Sources/MacUtilityHelper/Services/Metrics/BatteryPowerSupport.swift
        Sources/MacUtilityHelper/Services/BoundedProcessRunner.swift
        Sources/MacUtilityHelper/Services/DetachedProcess.swift
        Sources/MacUtilityHelper/Services/ShellSupport.swift
        Sources/MacUtilityHelper/Services/PortManager/PortManagerSupport.swift
        Sources/MacUtilityHelper/Services/Metrics/NetworkProcessSupport.swift
        Sources/MacUtilityHelper/Services/Metrics/NetworkSampler.swift
        Sources/MacUtilityHelper/Services/Metrics/NetworkAddressService.swift
        Sources/MacUtilityHelper/Services/Metrics/SpeedTest.swift
        Sources/MacUtilityHelper/Services/Metrics/PeripheralBatterySampler.swift
        Sources/MacUtilityHelper/Services/Metrics/PeripheralBatterySupport.swift
        Sources/MacUtilityHelper/Services/Metrics/DiskSupport.swift
        Sources/MacUtilityHelper/Services/Metrics/MonitorSamplingPolicy.swift
        Sources/MacUtilityHelper/Services/Metrics/USBDeviceSampler.swift
        Sources/MacUtilityHelper/Services/Metrics/CPUCoreSampler.swift
        Sources/MacUtilityHelper/Services/Metrics/MaxCapacityProbe.swift
        Sources/MacUtilityHelper/Services/Metrics/TemperatureSensorSelector.swift
        Sources/MacUtilityHelper/Services/Metrics/SustainedAlertGate.swift
        Sources/MacUtilityHelper/Services/WindowLayout/WindowLayoutSupport.swift
        Sources/MacUtilityHelper/Services/WindowLayout/WindowStageManagerSupport.swift
        Sources/MacUtilityHelper/Core/WindowStageManagerStrings.swift
        Sources/MacUtilityHelper/Core/WindowEdgeSnapRestoreStrings.swift
        Sources/MacUtilityHelper/Services/WindowLayout/WindowGestureSupport.swift
        Sources/MacUtilityHelper/Core/WindowDirectionalStrings.swift
        Sources/MacUtilityHelper/Core/PointerDisplayStrings.swift
        Sources/MacUtilityHelper/Core/GraphScaleStrings.swift
        Sources/MacUtilityHelper/Core/NotchLowBatteryStrings.swift
        Sources/MacUtilityHelper/Services/CleaningMode/CleaningUnlockCounter.swift
        Sources/MacUtilityHelper/Services/CleaningMode/CleaningMouseReleaseGate.swift
        Sources/MacUtilityHelper/Services/Display/ExtraBrightnessSupport.swift
        Sources/MacUtilityHelper/Services/Display/BrightnessSupport.swift
        Sources/MacUtilityHelper/Services/Display/MonitorVolumeKeySettings.swift
        Sources/MacUtilityHelper/Services/Display/LidDimmingSupport.swift
        Sources/MacUtilityHelper/Services/Cleaner/CleanerSupport.swift
        Sources/MacUtilityHelper/Services/Cleaner/CleanerPolicy.swift
        Sources/MacUtilityHelper/Services/Cleaner/CleanerSchedule.swift
        Sources/MacUtilityHelper/Services/Uninstall/UninstallerSupport.swift
        Sources/MacUtilityHelper/Services/ManagedDownloads/WhatsAppDownloadSupport.swift
        Sources/MacUtilityHelper/Core/SecureInputSupport.swift
        Tests/*.swift
        build/generated-tests/*.swift
    )
    TEST_OUTPUT_FILE_MAP="$TEST_OBJECT_DIR/output-file-map.json"
    write_swift_output_file_map "$TEST_OUTPUT_FILE_MAP" "$TEST_OBJECT_DIR" "${TEST_SOURCES[@]}"
    echo "▸ Building & running tests against $(basename "$SDK")…"
    swiftc -Onone -incremental -enable-batch-mode -j "${MUH_JOBS:-6}" \
        -module-name VorssaintTests -output-file-map "$TEST_OUTPUT_FILE_MAP" \
        -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" \
        "${VM_STATISTICS_COMPAT_FLAGS[@]}" "${HID_EVENT_SYSTEM_FLAGS[@]}" \
        "${CORE_AUDIO_TAP_FLAGS[@]}" "${GIF_CODEC_FLAGS[@]}" \
        "${TEST_SOURCES[@]}" "${GIF_CODEC_OBJECTS[@]}" -o build/metrics-tests
    test_status=0
    ./build/metrics-tests "${TEST_ARGS[@]}" || test_status=$?
    if (( ${#TEST_ARGS} == 0 )); then
        ./Tests/PreferenceCleanupTests.sh || test_status=1
        ./Tests/UninstallSpacesTests.sh || test_status=1
        ./Tests/FinderExtensionUninstallTests.sh || test_status=1
        ./Tests/DeveloperInstallIsolationTests.sh || test_status=1
    fi
    discard_test_preferences || test_status=1
    exit $test_status
fi

echo "▸ Compiling ($BUILD_CONFIGURATION) against $(basename "$SDK")…"
APP_SOURCES=(Sources/MacUtilityHelper/**/*.swift)
if (( ! DEV )); then
    # A release starts from an empty build directory, so nothing an earlier
    # build left behind (an old icon catalog, a staged bundle) can reach it.
    # Only the compiler's incremental records stay: they rebuild whatever
    # changed since, and a fresh checkout has none.
    find build -mindepth 1 -maxdepth 1 ! -name objects ! -name metrics-tests ! -name generated-tests -exec rm -rf {} + 2>/dev/null || true
fi
APP_OBJECT_DIR="build/objects/$EXECUTABLE"
mkdir -p build "$APP_OBJECT_DIR"
APP_OUTPUT_FILE_MAP="$APP_OBJECT_DIR/output-file-map.json"
write_swift_output_file_map "$APP_OUTPUT_FILE_MAP" "$APP_OBJECT_DIR" "${APP_SOURCES[@]}"
# Without -j the driver compiles one file at a time, and without batch mode
# each file's compiler parses the whole module again: a clean release took a
# quarter of an hour. Batches share that work and run on every core, and the
# optimization stays per file, as before.
swiftc "${APP_OPTIMIZATION_FLAGS[@]}" -incremental -enable-batch-mode -j "${MUH_JOBS:-6}" \
    -output-file-map "$APP_OUTPUT_FILE_MAP" \
    -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" "${VM_STATISTICS_COMPAT_FLAGS[@]}" "${HID_EVENT_SYSTEM_FLAGS[@]}" \
    "${CORE_AUDIO_TAP_FLAGS[@]}" "${GIF_CODEC_FLAGS[@]}" \
    "${BUILD_VARIANT_FLAGS[@]}" \
    "${APP_SOURCES[@]}" "${GIF_CODEC_OBJECTS[@]}" -o "build/$EXECUTABLE"
xcrun dyld_info -imports "build/$EXECUTABLE" | awk -f Tests/AudioTapImports.awk

echo "▸ Compiling Finder New File extension…"
swiftc -O -parse-as-library -application-extension -emit-executable \
    -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" "${BUILD_VARIANT_FLAGS[@]}" \
    Sources/FinderNewFileExtension/FinderNewFileExtension.swift \
    Sources/MacUtilityHelper/Core/FinderNewFileSupport.swift \
    Sources/MacUtilityHelper/Core/FinderNewFileStrings.swift \
    -framework AppKit -framework FinderSync -Xlinker -e -Xlinker _NSExtensionMain \
    -o build/MacUtilityHelperFinderNewFile

echo "▸ Compiling protected fan helper…"
swiftc -O -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" "${BUILD_VARIANT_FLAGS[@]}" \
    Sources/MacUtilityHelper/Services/FanControl/FanControlSupport.swift \
    Sources/MacUtilityHelper/Services/FanControl/FanControlXPC.swift \
    Sources/MacUtilityHelper/Services/SystemMonitor/SMCClient.swift \
    Sources/MacUtilityHelper/Services/Metrics/TemperatureSensorSelector.swift \
    Sources/MacUtilityHelper/Services/FanControl/FanControlHardware.swift \
    Sources/FanControlHelper/main.swift \
    -o "build/$FAN_HELPER_ID"
"build/$FAN_HELPER_ID" --selftest

echo "▸ Compiling Now Playing adapter…"
swiftc -O -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" -emit-library \
    -module-name MacUtilityHelperNowPlaying \
    Sources/NowPlayingAdapter/NowPlayingAdapter.swift \
    Sources/NowPlayingAdapter/NowPlayingQueue.swift \
    Sources/NowPlayingAdapter/NowPlayingSelection.swift \
    Sources/MacUtilityHelper/Services/Notch/NotchPlaybackSource.swift \
    Sources/MacUtilityHelper/Services/Notch/NotchPlaybackCommand.swift \
    -o "build/$NOW_PLAYING_ADAPTER"

echo "▸ Generating app icon…"
# Use the same pinned SDK as the app build: the default MacOSX.sdk may be 27,
# whose Command Line Tools copy is missing Foundation headers MakeIcon needs.
swift -sdk "$SDK" Tools/MakeIcon.swift build/AppIcon.iconset
xattr -c -r build/AppIcon.iconset build/AppIcon.icns build/MenuBarIcon.png build/MenuBarIcon@2x.png build/BrandMark.png 2>/dev/null || true
echo "▸ Assembling and signing bundle…"
STAGE_TMP="$(mktemp -d)"
STAGE="$STAGE_TMP/$APP_NAME.app"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources" \
    "$STAGE/Contents/Library/LaunchDaemons" "$STAGE/Contents/Library/LaunchServices"
cp "build/$EXECUTABLE" "$STAGE/Contents/MacOS/$EXECUTABLE"
cp "build/$FAN_HELPER_ID" "$STAGE/Contents/Library/LaunchServices/$FAN_HELPER_ID"
mkdir -p "$STAGE/Contents/Frameworks"
cp "build/$NOW_PLAYING_ADAPTER" "$STAGE/Contents/Frameworks/$NOW_PLAYING_ADAPTER"
cp Resources/now-playing.pl "$STAGE/Contents/Resources/now-playing.pl"
cp Resources/agent-prices.json "$STAGE/Contents/Resources/agent-prices.json"
cp Resources/io.github.tanzid356.macutilityhelper.fan-control.plist \
    "$STAGE/Contents/Library/LaunchDaemons/$FAN_HELPER_ID.plist"
cp Resources/Info.plist "$STAGE/Contents/Info.plist"
FINDER_EXTENSION="$STAGE/Contents/PlugIns/MacUtilityHelperFinderNewFile.appex"
mkdir -p "$FINDER_EXTENSION/Contents/MacOS" "$FINDER_EXTENSION/Contents/Resources"
cp build/MacUtilityHelperFinderNewFile "$FINDER_EXTENSION/Contents/MacOS/"
cp Resources/FinderNewFileExtension/Info.plist "$FINDER_EXTENSION/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $APP_BUNDLE_ID.finder-new-file" "$FINDER_EXTENSION/Contents/Info.plist"
for lproj in Resources/FinderNewFileExtension/*.lproj(N); do
    cp -R "$lproj" "$FINDER_EXTENSION/Contents/Resources/"
done
cp -R Resources/FinderNewFileTemplates "$STAGE/Contents/Resources/"
cp LICENSE TRADEMARKS.md NOTICE.md "$STAGE/Contents/Resources/"
cp CHANGELOG.md "$STAGE/Contents/Resources/CHANGELOG.md"
for lproj in Resources/*.lproj(N); do
    cp -R "$lproj" "$STAGE/Contents/Resources/"
done
if (( DEV )); then
    # A distinct identity so the Developer build installs and runs next to the
    # official app, with its own permissions, preferences and login item.
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $APP_BUNDLE_ID" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleURLTypes:0:CFBundleURLName $APP_BUNDLE_ID.finder-new-file" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleURLTypes:0:CFBundleURLSchemes:0 muh-dev-new-file" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleName $APP_NAME" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $APP_NAME" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable $EXECUTABLE" "$STAGE/Contents/Info.plist"
    FAN_PLIST="$STAGE/Contents/Library/LaunchDaemons/$FAN_HELPER_ID.plist"
    /usr/libexec/PlistBuddy -c "Set :Label $FAN_HELPER_ID" "$FAN_PLIST"
    /usr/libexec/PlistBuddy -c "Set :BundleProgram Contents/Library/LaunchServices/$FAN_HELPER_ID" "$FAN_PLIST"
    /usr/libexec/PlistBuddy -c "Delete :MachServices:io.github.tanzid356.macutilityhelper.fan-control" "$FAN_PLIST"
    /usr/libexec/PlistBuddy -c "Add :MachServices:$FAN_HELPER_ID bool true" "$FAN_PLIST"
    # Stamp the source commit + build time so the running dev app shows (in About)
    # exactly which code it was compiled from. Lets you verify it matches HEAD before
    # testing, instead of unknowingly running a stale build. Dev-only; never shipped.
    SHA="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
    [[ -n "$(git status --porcelain 2>/dev/null)" ]] && SHA="$SHA-dirty"
    /usr/libexec/PlistBuddy -c "Add :VorssaintBuildCommit string '$SHA · $(date '+%Y-%m-%d %H:%M')'" "$STAGE/Contents/Info.plist"
    echo "  stamped dev build: $SHA"
fi
FAN_HELPER_VERSION="$(
    export LC_ALL=C
    /usr/bin/shasum -a 256 \
        "$STAGE/Contents/Library/LaunchServices/$FAN_HELPER_ID" \
        "$STAGE/Contents/Library/LaunchDaemons/$FAN_HELPER_ID.plist" \
        | /usr/bin/awk '{print $1}' | /usr/bin/shasum -a 256 \
        | /usr/bin/awk '{print $1}'
)"
/usr/libexec/PlistBuddy -c "Add :VorssaintFanControlHelperVersion string '$FAN_HELPER_VERSION'" \
    "$STAGE/Contents/Info.plist"
printf 'APPL????' > "$STAGE/Contents/PkgInfo"
cp build/AppIcon.icns "$STAGE/Contents/Resources/AppIcon.icns"
cp Sources/RecorderGIFCodec/vendor/cgif/LICENSE "$STAGE/Contents/Resources/cgif-LICENSE.txt"
cp build/MenuBarIcon.png build/MenuBarIcon@2x.png build/BrandMark.png "$STAGE/Contents/Resources/"
if [[ -f build/Assets.car ]]; then
    cp build/Assets.car "$STAGE/Contents/Resources/Assets.car"
fi
if [[ -d Resources/Gifs ]]; then
    mkdir -p "$STAGE/Contents/Resources/Gifs"
    cp Resources/Gifs/*.gif "$STAGE/Contents/Resources/Gifs/"
fi
if ! cmp -s Resources/Gifs/highlights-notch.gif "$STAGE/Contents/Resources/Gifs/highlights-notch.gif"; then
    echo "Dynamic Island tour GIF is missing or differs from the bundled copy" >&2
    exit 1
fi
if [[ -d Resources/Images ]]; then
    mkdir -p "$STAGE/Contents/Resources/Images"
    cp Resources/Images/* "$STAGE/Contents/Resources/Images/"
fi
xattr -c -r "$STAGE" 2>/dev/null || true

# Signing, in order of preference:
#   1. Developer ID Application — the real, Apple-issued identity used for
#      notarized releases. Signed with the hardened runtime (required for
#      notarization), the app's entitlements and a secure timestamp. Gives a
#      stable, team-based designated requirement, so permissions persist across
#      updates AND Gatekeeper shows no "unverified developer" warning.
#   2. "Mac Utility Helper Local Signing" — the legacy stable self-signed identity, kept
#      as a fallback so contributors without a Developer ID still get a constant
#      designated requirement across their local builds.
#   3. Ad-hoc — fresh clone with no identity at all.
DEVID=""
# Both builds use the same read-only domain for menu presentation; only
# the bundle identifier differs. File requests are authenticated separately.
cp "$ENTITLEMENTS" "$STAGE/Contents/Resources/Signing.entitlements"
FINDER_MENU_ENTITLEMENTS="$FINDER_EXTENSION/Contents/Resources/Signing.entitlements"
cp Resources/FinderNewFileExtension/Entitlements.plist "$FINDER_MENU_ENTITLEMENTS"
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.temporary-exception.shared-preference.read-only array' "$FINDER_MENU_ENTITLEMENTS"
/usr/libexec/PlistBuddy -c "Add :com.apple.security.temporary-exception.shared-preference.read-only:0 string $APP_BUNDLE_ID.finder-new-file-menu" "$FINDER_MENU_ENTITLEMENTS"
codesign_app() {
    local target="$1"
    if [[ -n "$DEVID" ]]; then
        sign_finder_new_file_extension "$target" "$DEVID" 1
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --entitlements "$target/Contents/Resources/Signing.entitlements" --sign "$DEVID" "$target"
    elif legacy_identity_installed; then
        sign_finder_new_file_extension "$target" "$LEGACY_IDENTITY"
        codesign --force --strip-disallowed-xattrs --sign "$LEGACY_IDENTITY" "$target"
    else
        sign_finder_new_file_extension "$target" -
        codesign --force --strip-disallowed-xattrs --sign - "$target"
    fi
}

codesign_fan_helper() {
    local target="$1"
    if [[ -n "$DEVID" ]]; then
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --identifier "$FAN_HELPER_ID" --sign "$DEVID" "$target"
    elif legacy_identity_installed; then
        codesign --force --strip-disallowed-xattrs --identifier "$FAN_HELPER_ID" \
            --sign "$LEGACY_IDENTITY" "$target"
    else
        codesign --force --strip-disallowed-xattrs --identifier "$FAN_HELPER_ID" --sign - "$target"
    fi
}

codesign_now_playing_adapter() {
    local target="$1"
    if [[ -n "$DEVID" ]]; then
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --identifier "$NOW_PLAYING_ADAPTER_ID" --sign "$DEVID" "$target"
    elif legacy_identity_installed; then
        codesign --force --strip-disallowed-xattrs --identifier "$NOW_PLAYING_ADAPTER_ID" \
            --sign "$LEGACY_IDENTITY" "$target"
    else
        codesign --force --strip-disallowed-xattrs --identifier "$NOW_PLAYING_ADAPTER_ID" --sign - "$target"
    fi
}

sign_bundle() {
    local bundle="$1"
    local executable="$bundle/Contents/MacOS/$EXECUTABLE"
    local helper="$bundle/Contents/Library/LaunchServices/$FAN_HELPER_ID"
    local adapter="$bundle/Contents/Frameworks/$NOW_PLAYING_ADAPTER"

    if [[ -n "$DEVID" ]]; then
        echo "  signing with Developer ID (hardened runtime): $DEVID"
    elif legacy_identity_installed; then
        echo "  signing with legacy self-signed identity: $LEGACY_IDENTITY"
    else
        echo "  signing ad-hoc (supply MUH_SIGN_IDENTITY for certificate signing)"
    fi
    [[ -f "$helper" ]] && codesign_fan_helper "$helper"
    [[ -f "$adapter" ]] && codesign_now_playing_adapter "$adapter"
    codesign_app "$bundle"

    # If local filesystem metadata invalidates the first signature, sign once
    # more. The installed Developer bundle is signed again after the final copy.
    if ! codesign --verify --deep --strict "$bundle" >/dev/null 2>&1; then
        echo "  re-signing after filesystem metadata settled"
        xattr -c -r "$bundle" 2>/dev/null || true
        [[ -f "$helper" ]] && codesign_fan_helper "$helper"
        [[ -f "$adapter" ]] && codesign_now_playing_adapter "$adapter"
        codesign_app "$bundle"
    fi
    [[ -f "$executable" ]] && codesign --verify --strict "$executable"
    [[ -f "$helper" ]] && codesign --verify --strict "$helper"
    [[ -f "$adapter" ]] && codesign --verify --strict "$adapter"
    codesign --verify --deep --strict "$bundle"
}

sign_installed_bundle() {
    local bundle="$1"
    wait_for_install_metadata "$bundle"
    sign_bundle "$bundle"
}

sign_bundle "$STAGE"

process_is_running() {
    local proc="$1"
    if (( ${#proc} > 15 )); then
        pgrep -f "/Contents/MacOS/$proc" >/dev/null 2>&1
    else
        pgrep -x "$proc" >/dev/null 2>&1
    fi
}

stop_process() {
    local proc="$1"
    if (( ${#proc} > 15 )); then
        pkill -f "/Contents/MacOS/$proc" 2>/dev/null || true
    else
        pkill -x "$proc" 2>/dev/null || true
    fi
    for _ in {1..50}; do
        if ! process_is_running "$proc"; then
            return 0
        fi
        sleep 0.1
    done
    echo "✗ $proc is still running — quit it and retry" >&2
    return 1
}

wait_for_install_metadata() {
    local bundle="$1"
    local missing
    for _ in {1..50}; do
        missing=0
        while IFS= read -r file; do
            if ! xattr -p com.apple.provenance "$file" >/dev/null 2>&1; then
                missing=1
                break
            fi
        done < <(find "$bundle/Contents" -type f ! -path "*/_CodeSignature/*")
        if (( missing == 0 )); then
            return 0
        fi
        sleep 0.1
    done
}

# Installed development builds only need the copy in /Applications. Retaining
# another app in each checkout pollutes application search with stale builds.
if (( DEV )); then
    for old_bundle in "build/stage/$APP_NAME.app" "build/stage.noindex/$APP_NAME.app"; do
        if [[ -d "$old_bundle" ]]; then
            /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
                -u "$PWD/$old_bundle" >/dev/null 2>&1 || true
            rm -rf "$old_bundle"
        fi
    done
fi

if (( !DEV || !INSTALL )); then
    STAGE_DIRECTORY="build/stage"
    (( DEV )) && STAGE_DIRECTORY="build/stage.noindex"
    mkdir -p "$STAGE_DIRECTORY"
    BUILD_STAGE="$STAGE_DIRECTORY/$APP_NAME.app"
    rm -rf "$BUILD_STAGE"
    ditto --noextattr --noqtn "$STAGE" "$BUILD_STAGE"
    xattr -c -r "$BUILD_STAGE" 2>/dev/null || true
    if ! codesign --verify --deep --strict "$BUILD_STAGE" >/dev/null 2>&1; then
        if xattr -lr "$BUILD_STAGE" 2>/dev/null | grep -Eq 'com\.apple\.(FinderInfo|ResourceFork|provenance|fileprovider)'; then
            echo "  staging copy has local filesystem metadata; temp bundle was verified"
        else
            codesign --verify --deep --strict "$BUILD_STAGE"
        fi
    fi
    echo "✓ Bundle ready: $BUILD_STAGE"
fi

if (( INSTALL )); then
    echo "▸ Installing into /Applications…"
    stop_process "$EXECUTABLE"
    INSTALL_DEST="/Applications/$APP_NAME.app"
    rm -rf "$INSTALL_DEST"
    ditto --noextattr --noqtn "$STAGE" "$INSTALL_DEST"
    sign_installed_bundle "$INSTALL_DEST"
    echo "✓ Installed: $INSTALL_DEST"
fi
