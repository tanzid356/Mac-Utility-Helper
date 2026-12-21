#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
name='Mac Utility Helper'
version=3.4.7
target="Distribution/Mac-Utility-Helper-$version.dmg"
(cd Distribution && shasum -a 256 -c SHA256SUMS)
mkdir "$stage/contents"
ditto -x -k "Distribution/Mac-Utility-Helper-$version.zip" "$stage/contents"
app="$stage/contents/$name.app"
codesign --verify --deep --strict "$app"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" = io.github.tanzid356.macutilityhelper
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" = "$version"
ln -s /Applications "$stage/contents/Applications"
# Build HFS+ without attaching a virtual device or controlling Finder.
hdiutil makehybrid -hfs -hfs-volume-name "$name" -o "$stage/volume.dmg" "$stage/contents"
hdiutil convert "$stage/volume.dmg" -format UDZO -imagekey zlib-level=9 -o "$stage/install.dmg"
hdiutil verify "$stage/install.dmg"
mv "$stage/install.dmg" "$target"
shasum -a 256 "$target"
