// UITestAnimationPolicyTests.swift — the UI-test launch's animation switch
// (#0686)

import SwiftUI
import Testing
import YardUI

@Suite("UI-test animation policy (#0686)")
struct UITestAnimationPolicyTests {

    @Test("an animated transaction comes out with no animation")
    func stripsAnimation() {
        var transaction = Transaction(animation: .default)
        UITestAnimationPolicy.disableAnimations(&transaction)
        #expect(transaction.animation == nil)
        #expect(transaction.disablesAnimations)
    }

    @Test("AppKit window and scroll animations are both switched off")
    func appKitDefaults() {
        #expect(UITestAnimationPolicy.appKitDefaults == [
            "NSAutomaticWindowAnimationsEnabled": false,
            "NSScrollAnimationEnabled": false,
        ])
    }
}
