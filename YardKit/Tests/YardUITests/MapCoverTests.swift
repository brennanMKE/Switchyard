// MapCoverTests.swift
//
// #0630 (umbrella #0629, guide §11 decision 50): Blame and File History
// cover the map full width, like Quick View, and win over it. Public API, no
// @testable.

import Testing
import YardUI

@Test func nothingOpenShowsTheMap() {
    #expect(MapCover.resolve(inspectorOpen: false, quickViewShown: false) == .none)
}

@Test func anOpenInspectorCoversTheMap() {
    #expect(MapCover.resolve(inspectorOpen: true, quickViewShown: false) == .fileInspector)
}

@Test func quickViewCoversTheMapWhenNoInspectorIsOpen() {
    #expect(MapCover.resolve(inspectorOpen: false, quickViewShown: true) == .quickView)
}

@Test func theInspectorWinsOverQuickView() {
    #expect(MapCover.resolve(inspectorOpen: true, quickViewShown: true) == .fileInspector)
}
