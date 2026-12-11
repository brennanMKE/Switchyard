// BarBelowTests.swift
//
// #0789: the main window's Transport bar is laid out below its content, so
// an HSplitView pane's scroll view ends at the bar's top edge instead of
// running on under it (where its last rows could never be scrolled into
// view). Measured by hosting the layout and reading the AppKit frames.

import AppKit
import SwiftUI
import Testing
@testable import YardUI

@MainActor
private func hostedSplitScrollFrame<Content: View>(_ content: Content) -> (scroll: NSRect, host: NSRect)? {
    let host = NSHostingView(rootView: content)
    host.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
    host.layoutSubtreeIfNeeded()
    func scrollViews(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews(in:))
    }
    guard let split = scrollViews(in: host).first(where: { sv in
        var v: NSView? = sv
        while let s = v { if s is NSSplitView { return true }; v = s.superview }
        return false
    }) else { return nil }
    return (split.convert(split.bounds, to: host), host.bounds)
}

private let barHeight: CGFloat = 40

@MainActor
private func split() -> some View {
    HSplitView {
        ScrollView { Color.gray.frame(height: 2000) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@Test("A bar below an HSplitView leaves the pane's scroll view ending at the bar's top edge")
@MainActor
func barBelowKeepsSplitPaneScrollAboveTheBar() throws {
    let measured = try #require(hostedSplitScrollFrame(
        split().barBelow { Color.red.frame(height: barHeight) }))
    // NSHostingView is flipped: y grows downward, so maxY is the bottom edge.
    #expect(abs(measured.scroll.maxY - (measured.host.maxY - barHeight)) < 1,
            "the scroll view ends at \(measured.scroll.maxY) in \(measured.host)")
}
