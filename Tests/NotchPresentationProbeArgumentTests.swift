// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modified for Mac Utility Helper, 2026-12-21. See NOTICE.md.

import Foundation

/// Any mode of the Developer presentation probe runs it on its own, rather
/// than launching the whole app, while ordinary launches still reach the app.
/// `Mode` is the table `runAndExit` dispatches on and `isRequested` the
/// production check, both generated from source.
enum NotchPresentationProbeArgumentTests {
    static func run(_ suite: TestSuite) {
        let binary = "/Applications/Mac Utility Helper (Developer).app/Contents/MacOS/VorssaintDeveloper"
        for mode in Probe.Mode.allCases {
            suite.expect(Probe.isRequested(by: [binary, mode.rawValue]),
                         "\(mode.rawValue) on its own runs the presentation probe")
        }
        suite.expect(Probe.isRequested(by: [binary, "--media-layout", "--glass"]),
                     "--media-layout with --glass runs the presentation probe")
        for launch in [[binary], [binary, "-featureAvailable.notch", "NO"], [binary, "--preview-notch-tour"]] {
            suite.expect(!Probe.isRequested(by: launch), "\(launch.dropFirst()) launches the app")
        }
    }
}
