// BatchReset.swift
//
// #0681 (umbrella #0678): many UI-test classes run in ONE `xcodebuild
// test-without-building` invocation (scripts/run-ui-tests-vm.sh), so the
// fixture and app-state reset that used to happen between invocations now
// happens here, in the test runner, before every test class.
//
// The run script arms the reset by writing `armedScript` inside the guest
// (guest-uitest.sh `arm`); it runs guest-uitest.sh `reset-between` for every
// fixture path. Nothing is armed on a development Mac, so in Xcode this
// observer does nothing. The runner is unsandboxed (UITestGit runs
// /usr/bin/git from it, measured 2026-10-05), so it can run the script.
//
// It resets before EVERY class, the first included: after a crash xcodebuild
// restarts the runner and carries on with the next class, and that class
// must not inherit the crashed one's repository.

import Foundation
import XCTest

/// The test bundle's principal class (`INFOPLIST_KEY_NSPrincipalClass`):
/// XCTest instantiates it once when the bundle loads, before any test runs.
final class BatchReset: NSObject, XCTestObservation {

    /// Written by `guest-uitest.sh arm`, removed by `guest-uitest.sh disarm`.
    static let armedScript = "/Users/admin/uitest-batch-reset.zsh"

    override init() {
        super.init()
        XCTestObservationCenter.shared.addTestObserver(self)
    }

    func testSuiteWillStart(_ testSuite: XCTestSuite) {
        // A class's suite holds test cases; the bundle and "Selected tests"
        // suites hold suites.
        guard testSuite.tests.contains(where: { $0 is XCTestCase }),
              FileManager.default.fileExists(atPath: Self.armedScript) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [Self.armedScript]
        // Not the runner's environment: it carries XCTest's DYLD_* settings.
        process.environment = [
            "HOME": NSHomeDirectory(),
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "USER": NSUserName(),
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let started = Date()
        do {
            try process.run()
        } catch {
            fatalError("BATCH RESET FAILED before \(testSuite.name): could not launch zsh: \(error)")
        }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        let seconds = String(format: "%.2f", Date().timeIntervalSince(started))
        // Test-runner stdout lands in the class's xcodebuild log, which is
        // what the run script and ui-test.sh read.
        print("BATCH RESET before \(testSuite.name): exit \(process.terminationStatus) in \(seconds) s")
        guard process.terminationStatus == 0 else {
            // A class that cannot start from pristine fixtures must not run:
            // crash the runner, so this class reports failed rather than
            // passing on another class's leftovers.
            fatalError("BATCH RESET FAILED before \(testSuite.name) (exit \(process.terminationStatus)): \(output)")
        }
    }
}
