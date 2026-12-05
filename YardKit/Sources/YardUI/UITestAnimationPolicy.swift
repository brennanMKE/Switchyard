// UITestAnimationPolicy.swift
//
// #0686: a UI-test launch (`-uiTestRealSurfaces`) runs with animations off.
// After every click or key press XCTest waits for the app to idle, and an
// animation in flight is not idle: the branch map's animated scroll to the
// selection held each arrow-key press for ~1.0 s (measured in the VM,
// `build/logs/ui-test-all-20261202-083350.log`). An ordinary launch never
// reads this type, so production behaviour is unchanged.

import SwiftUI

public nonisolated enum UITestAnimationPolicy {
    /// AppKit's own animations -- window and sheet open/close, animated
    /// scrolling -- registered (not persisted) for the launch.
    public static let appKitDefaults: [String: Bool] = [
        "NSAutomaticWindowAnimationsEnabled": false,
        "NSScrollAnimationEnabled": false,
    ]

    /// Strips the animation from every SwiftUI transaction under the view
    /// it is applied to, including `withAnimation` blocks and implicit
    /// `.animation(_:value:)` modifiers.
    public static func disableAnimations(_ transaction: inout Transaction) {
        transaction.animation = nil
        transaction.disablesAnimations = true
    }
}
