#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")"
name="Mac Utility Helper.app"
dest="${MUH_APP_DIR:-$HOME/Applications}"
if [[ -e "$dest/$name" || -L "$dest/$name" ]]; then
  echo "The destination already contains $name. No files changed. Quit it and move it aside first." >&2
  exit 1
fi
mkdir -p "$dest"
tmp="$(mktemp -d "$dest/.muh.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
if [[ -f Distribution/Mac-Utility-Helper-3.4.7.zip ]]; then
  (cd Distribution && /usr/bin/shasum -a 256 -c SHA256SUMS)
  /usr/bin/ditto -x -k Distribution/Mac-Utility-Helper-3.4.7.zip "$tmp"
else
  /bin/zsh ./build.sh
  /usr/bin/ditto "build/stage/$name" "$tmp/$name"
fi
/usr/bin/codesign --verify --deep --strict "$tmp/$name"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$tmp/$name/Contents/Info.plist")" = io.github.tanzid356.macutilityhelper
/bin/mv -n "$tmp/$name" "$dest/"
test ! -e "$tmp/$name"
echo "Installed at $dest/$name"
if [[ "${MUH_NO_OPEN:-0}" != 1 ]]; then /usr/bin/open "$dest/$name"; fi
