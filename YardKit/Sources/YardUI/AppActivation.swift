// AppActivation.swift
//
// #0696: the app's activations as a count, for #0447's refresh.
//
// #0447 refreshed on `.onChange(of: appearsActive)`. That is a Bool, and
// `onChange` compares the value at one render with the value at the next:
// when the app resigns and regains active between two renders, both
// renders read `true` and no change is seen. Measured in the 2026-12-04
// batch run (build/ui-tests/20261204-210205-39994/batch-02): Finder held
// the front for one 33 ms frame of the screen recording while Switchyard
// was finishing its first load, and the window never refreshed. A count
// never returns to an earlier value, so every activation changes it.

import AppKit
import Observation

/// #0696: counts `NSApplication.didBecomeActiveNotification`. Each
/// `ContentView` refreshes in place when `count` changes.
@Observable
public final class AppActivation {
    /// The app's instance, observing the default center.
    public static let shared = AppActivation(center: .default)

    /// Activations seen since this instance was made.
    public private(set) var count = 0

    @ObservationIgnored private let center: NotificationCenter
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    /// Tests pass their own center, so nothing they post reaches the app.
    public init(center: NotificationCenter) {
        self.center = center
        observer = center.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.count += 1 }
        }
    }

    isolated deinit {
        if let observer { center.removeObserver(observer) }
    }
}
