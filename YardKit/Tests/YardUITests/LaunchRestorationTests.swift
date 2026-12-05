// LaunchRestorationTests.swift
//
// #0679: a relaunch after a force-quit or crash must open a window, never
// come up windowless. The app's `init()` calls `LaunchRestoration.apply(to:
// .standard)`; these pin what that call writes. A throwaway suite keeps the
// test off the real defaults domain.
//
// Not @testable — the app target consumes this as public API.

import Foundation
import Testing
import YardUI

@Test("the key is the one AppKit reads to skip persisted window state")
func launchRestorationKeyIsAppKits() {
    #expect(LaunchRestoration.ignorePersistedStateKey == "ApplePersistenceIgnoreState")
}

@Test("apply writes true for ApplePersistenceIgnoreState, over an earlier false")
func launchRestorationApplyWritesTrue() throws {
    let suite = "LaunchRestorationTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    defaults.set(false, forKey: "ApplePersistenceIgnoreState")
    LaunchRestoration.apply(to: defaults)

    #expect(defaults.object(forKey: "ApplePersistenceIgnoreState") as? Bool == true)
}
