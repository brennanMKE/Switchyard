// BarBelow.swift
//
// #0789: a bar pinned at a view's bottom edge, laid out below the view
// rather than over it. `.safeAreaInset(edge: .bottom)` only shrinks the safe
// area: scroll views run on under the bar and are trusted to inset their own
// content. The panes of an `HSplitView` (an `NSSplitView`) never receive that
// inset, so their last rows sat under the main window's Transport bar and
// could not be scrolled out from under it. A `VStack` sibling cannot overlap.

import SwiftUI

extension View {
    /// `bar` directly below this view, sharing its width; the view gets the
    /// height the bar does not take.
    func barBelow<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        VStack(spacing: 0) {
            self
            bar()
        }
    }
}
