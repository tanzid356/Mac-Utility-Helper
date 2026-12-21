#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d)"
cleanup() {
    if [[ -d "$stage/mount/$name.app" ]]; then
        hdiutil detach "$stage/mount" || return 1
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
name='Mac Utility Helper'
version=3.4.7
target="Distribution/Mac-Utility-Helper-$version.dmg"
(cd Distribution && shasum -a 256 -c SHA256SUMS)
mkdir "$stage/contents"
ditto -x -k --norsrc "Distribution/Mac-Utility-Helper-$version.zip" "$stage/contents"
app="$stage/contents/$name.app"
xattr -cr "$app"
codesign --verify --deep --strict "$app"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" = io.github.tanzid356.macutilityhelper
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" = "$version"
ln -s /Applications "$stage/contents/Applications"
# Use native HFS+ to preserve the app bundle's signature on the mounted image.
hdiutil create -volname "$name" -fs HFS+ -format UDZO -srcfolder "$stage/contents" "$stage/install.dmg"
hdiutil verify "$stage/install.dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$stage/mount" "$stage/install.dmg"
test "$(readlink "$stage/mount/Applications")" = /Applications
codesign --verify --deep --strict "$stage/mount/$name.app"
cmp "$stage/mount/$name.app/Contents/MacOS/MacUtilityHelper" "$app/Contents/MacOS/MacUtilityHelper"
hdiutil detach "$stage/mount"
mv "$stage/install.dmg" "$target"
(cd Distribution && shasum -a 256 "Mac-Utility-Helper-$version.dmg" "Mac-Utility-Helper-$version.zip" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
