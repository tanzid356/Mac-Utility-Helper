#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/Mac Utility Helper.app"
ditto --norsrc --noextattr "build/stage/Mac Utility Helper.app" "$app"
codesign --verify --strict --deep "$app"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" = 3.4.7
mkdir -p Distribution Casks
zipname="Mac-Utility-Helper-3.4.7.zip"
ditto -c -k --keepParent --norsrc "$app" "Distribution/$zipname"
(cd Distribution && shasum -a 256 "$zipname" > SHA256SUMS)
sha="$(cut -d' ' -f1 Distribution/SHA256SUMS)"
cat > Casks/mac-utility-helper.rb <<RUBY
cask "mac-utility-helper" do
  version "3.4.7"
  sha256 "$sha"

  url "https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/Mac-Utility-Helper-#{version}.zip"
  name "Mac Utility Helper"
  desc "Menu bar tools for windows, clipboard, sound and system monitoring"
  homepage "https://github.com/tanzid356/Mac-Utility-Helper"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Mac Utility Helper.app"
end
RUBY
ruby -c Casks/mac-utility-helper.rb
