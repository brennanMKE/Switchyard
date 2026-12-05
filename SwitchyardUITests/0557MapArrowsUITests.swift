import XCTest

/// #0557: ↓ and ↑ step the History selection through its lane. A plain arrow
/// key carries `.function`, which the map's key handler read as a modifier,
/// so it ignored every arrow.
///
/// #0691 (from #0399): before any selection, the third commit's map row is
/// compact -- one node and its chips, not a two-line subject/SHA/author row.
/// The height is `BranchMapGeometry.rowHeight`, unit-tested in
/// `BranchMapGeometryTests`; this checks the window draws rows at it.
final class Spike0557MapArrowsUITests: XCTestCase {
    @MainActor
    func testArrowsStepThroughTheLane() {
        let app = XCUIApplication()
        app.launchWithFixtureRepository()
        let row = app.historyRows(containing: UITestFixture.thirdSubject).firstMatch
        XCTAssertTrue(row.waitFast(timeout: 30), "no History row for the third commit")
        XCTAssertLessThanOrEqual(
            row.frame.height, 26,
            "a History row is \(row.frame.height) pt tall -- it still lays out commit text")
        app.selectHistoryRow(subject: UITestFixture.thirdSubject)
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(detailHeadline(app, UITestFixture.secondSubject).waitFast(timeout: 10),
                      "↓ did not select the commit below \"0382 third commit\"")
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(detailHeadline(app, UITestFixture.thirdSubject).waitFast(timeout: 10),
                      "↑ did not select the commit above \"0382 second commit\"")
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "history-arrows"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The Detail pane's headline: the selected commit's subject on its own.
    @MainActor
    private func detailHeadline(_ app: XCUIApplication, _ subject: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", subject, subject)).firstMatch
    }
}
