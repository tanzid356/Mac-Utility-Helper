cask "mac-utility-helper" do
  version "3.4.7"
  sha256 "29d58cf81a2ddefcc5c41148d0aaa9eb286225b2b632278a877f72d378ad7b74"

  url "https://github.com/tanzid356/Mac-Utility-Helper/releases/download/v3.4.7-beta.1/Mac-Utility-Helper-#{version}.zip"
  name "Mac Utility Helper"
  desc "Menu bar tools for windows, clipboard, sound and system monitoring"
  homepage "https://github.com/tanzid356/Mac-Utility-Helper"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Mac Utility Helper.app"
end
