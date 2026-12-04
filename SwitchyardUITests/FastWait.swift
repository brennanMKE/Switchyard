// FastWait.swift
//
// #0680 (umbrella #0678): XCUIElement.waitForExistence(timeout:) has a ONE
// SECOND floor in the guest's Xcode 27 -- it is an XCTNSPredicateExpectation
// on `existsNoRetry` whose first check comes ~1.05 s after the call even when
// the element is already on screen (measured 2026-12-04 in
// build/ui-tests/20261204-141931-72735: "Waiting 30.0s for … to exist" at
// t = 2.89 s, its only check at t = 3.94 s). The 2026-12-02 full run made 1,083
// such waits and 1,000 of them passed on that first check: ~17 min of floor.
// `waitFast` checks at once, then every 0.1 s, with the same timeout and the
// same Bool, so every call site keeps its meaning -- only the floor goes.

import Darwin
import XCTest

/// Polls `condition` now and then every 0.1 s until it holds or `timeout`
/// passes. A wait bound, not a timing assertion: nothing compares elapsed time.
@MainActor
func pollUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    if condition() { return true }
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        usleep(100_000)
        if condition() { return true }
    }
    return condition()
}

extension XCUIElement {
    /// `waitForExistence(timeout:)` without its one-second floor.
    @MainActor
    func waitFast(timeout: TimeInterval) -> Bool {
        pollUntil(timeout: timeout) { exists }
    }
}
