// LaunchRestoration.swift
//
// #0679: every Switchyard scene sets `.restorationBehavior(.disabled)`, so
// AppKit's persisted window state can only ever restore nothing. After a
// force-quit or crash that state is still on disk, the next launch logs
// `_reopenWindowsAsNecessary… hasPersistentStateToRestore=1`, AppKit takes
// the restore path instead of opening the default window, and the app comes
// up with a menu bar and no window (measured in the VM, #0677 round 2).
// Telling AppKit to ignore persisted state makes every launch a fresh one —
// the same switch the UI-test guest reset sets with `defaults write`, now
// owned by the app.

import Foundation

/// `nonisolated` on purpose: stateless, and the target's MainActor-by-default
/// isolation would otherwise fence it away from the app's `init()` and tests.
nonisolated public enum LaunchRestoration {

    /// The user-defaults key AppKit reads at launch to skip restoring
    /// persisted window state. Spelled once, here.
    public static let ignorePersistedStateKey = "ApplePersistenceIgnoreState"

    /// Writes `ignorePersistedStateKey = true` into `defaults`. Written, not
    /// registered: a persisted value is already in place before AppKit starts
    /// on every launch after the first, so the result never depends on when
    /// AppKit reads the key relative to the app's `init()`.
    public static func apply(to defaults: UserDefaults) {
        defaults.set(true, forKey: ignorePersistedStateKey)
    }
}
