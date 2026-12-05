// AppActivationTests.swift
//
// #0696: every app activation changes `AppActivation.count`, including a
// resign-and-regain that a Bool such as `appearsActive` would read as no
// change at all. Each test owns its NotificationCenter, so nothing posted
// here reaches another test or the app.

import AppKit
import Foundation
import Testing
import YardUI

@MainActor
@Test("Each didBecomeActive notification adds one to the count")
func eachActivationAddsOne() {
    let center = NotificationCenter()
    let activation = AppActivation(center: center)
    #expect(activation.count == 0)
    center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
    #expect(activation.count == 1)
    center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
    #expect(activation.count == 2)
}

@MainActor
@Test("A resign and regain back to back still changes the count")
func resignThenRegainChangesTheCount() {
    // The batch run's shape: the app resigns and regains active before it
    // renders again. The value a view read before must differ afterwards.
    let center = NotificationCenter()
    let activation = AppActivation(center: center)
    let before = activation.count
    center.post(name: NSApplication.didResignActiveNotification, object: nil)
    center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
    #expect(activation.count != before)
}

@MainActor
@Test("Other notifications leave the count alone")
func otherNotificationsAreIgnored() {
    let center = NotificationCenter()
    let activation = AppActivation(center: center)
    center.post(name: NSApplication.didResignActiveNotification, object: nil)
    center.post(name: NSWindow.didBecomeKeyNotification, object: nil)
    #expect(activation.count == 0)
}
