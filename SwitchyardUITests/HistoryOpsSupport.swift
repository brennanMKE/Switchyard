// HistoryOpsSupport.swift
//
// #0591 (umbrella #0590): the history-operation fixture
// scripts/uitest-fixtures/make-history-ops-fixture.sh generates inside the
// guest — keep the two in sync — and the UI steps every history spike
// shares: launch on one fixture copy, choose a Commit-menu item, choose
// Edit ▸ Undo <title>, keep a screenshot.

import XCTest

enum HistoryFixture {
    static let directory = "/Users/admin/uitest-history"
    /// One copy per spike class, named for it (see the script's header).
    static func path(_ copy: String) -> String { "\(directory)/\(copy)" }

    static let rootSubject = "hist root"
    static let sharedSubject = "hist shared"
    static let mainThreeSubject = "hist main three"
    static let mainTipSubject = "hist main tip"
    static let ffSubject = "ff topic commit"
    static let divergedOneSubject = "diverged topic one"
    static let divergedTwoSubject = "diverged topic two"
    static let clashSubject = "clash topic commit"
    static let pickSubject = "pick source commit"
    static let rebaseOneSubject = "rebase topic one"
    static let rebaseTwoSubject = "rebase topic two"
    /// `stack`, newest first — four commits so none folds (#0427).
    static let stackTip = "stack tip"
    static let stackSplit = "stack split"
    static let stackTwo = "stack two"
    static let stackOne = "stack one"
    static let stackSubjects = [stackTip, stackSplit, stackTwo, stackOne]
}

extension XCUIApplication {
    /// Launches the app on one history fixture copy with the real panes.
    @MainActor
    func launchWithHistoryFixture(_ copy: String) {
        launchArguments = ["-uiTestRepository", HistoryFixture.path(copy), "-uiTestRealSurfaces"]
        launch()
        let tree = debugDescription
        XCTAssertTrue(
            windows.firstMatch.waitForExistence(timeout: 60),
            "The app launched but opened no window within 60 s — its element " +
            "tree starts with: \(String(tree.prefix(1200)))",
            file: #filePath, line: #line)
    }

    /// Chooses `title` from the menu bar's Commit menu, once it is enabled
    /// (see `chooseEnabledMenuItem`). An item that never enables fails
    /// naming its reason — a disabled item carries it in `.help`, which
    /// XCTest reads as its value.
    ///
    /// #0672: the app disables every Commit-menu item while an operation
    /// runs and while it reloads after one (`CommitActionRules.reason`,
    /// "Another operation is still running"), and git shows a fold before
    /// that reload ends — so back-to-back operations found the item
    /// disabled, as #0663 found Edit ▸ Undo.
    @MainActor
    func chooseCommitMenuItem(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        chooseEnabledMenuItem(menu: "Commit", title, file: file, line: line)
    }

    /// Chooses Edit ▸ `title` (e.g. "Undo Merge"), asserting the item exists
    /// under that exact name — the journal entry's operation title — and
    /// waiting for it to be enabled (#0663: the app disables Undo/Redo while
    /// a traversal runs and while it reloads after one,
    /// `JournalMenu.undoDisabledReason(busy:)`).
    @MainActor
    func chooseEditMenuItem(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        chooseEnabledMenuItem(menu: "Edit", title, offeredPrefix: "Undo", file: file, line: line)
    }

    /// Opens the menu bar's `menu` and clicks `title` once it is enabled,
    /// for at most 30 s. Clicking a disabled menu item does nothing, and a
    /// menu validates its items when it opens, so a disabled sighting closes
    /// the menu (Escape) and opens it again (#0663, #0672). A missing item
    /// fails at once, listing the items whose titles start with
    /// `offeredPrefix` so a renamed title is obvious.
    @MainActor
    private func chooseEnabledMenuItem(
        menu: String, _ title: String, offeredPrefix: String? = nil,
        file: StaticString, line: UInt
    ) {
        let deadline = Date().addingTimeInterval(30)
        while true {
            menuBars.menuBarItems[menu].click()
            let item = menuBars.menuItems[title]
            guard item.waitForExistence(timeout: 10) else {
                let offered = offeredPrefix.map { prefix in
                    "; it offers \(menuBars.menuItems.matching(NSPredicate(format: "title BEGINSWITH %@", prefix)).allElementsBoundByIndex.map(\.title))"
                } ?? ""
                typeKey(.escape, modifierFlags: [])
                XCTFail("the \(menu) menu offers no “\(title)”\(offered)", file: file, line: line)
                return
            }
            if item.isEnabled {
                item.click()
                return
            }
            let reason = String(describing: item.value ?? "")
            let state = item.debugDescription
            typeKey(.escape, modifierFlags: [])
            if Date() >= deadline {
                XCTFail("\(menu) ▸ “\(title)” stayed disabled for 30 s: \(reason) — \(state)",
                        file: file, line: line)
                return
            }
            usleep(500_000)
        }
    }

    /// A button in the front window by its exact label or title. Scoped to
    /// the window because an unscoped `buttons["OK"]` also matches the
    /// Touch Bar's copy, which cannot be clicked (measured: "cannot be
    /// called with Touch Bar elements", #0592's first VM run; #0457).
    @MainActor
    func windowButton(_ title: String) -> XCUIElement {
        windows.firstMatch.buttons.matching(
            NSPredicate(format: "label == %@ OR title == %@", title, title)).firstMatch
    }

    /// Clicks the front alert's OK and waits for the alert to close. The
    /// button is reached through the alert's sheet: Return did not dismiss
    /// it in the guest (measured, the planner's second VM run — the alert
    /// was still up in the final hierarchy), and an unscoped
    /// `buttons["OK"]` hits the Touch Bar copy.
    @MainActor
    func dismissAlert(file: StaticString = #filePath, line: UInt = #line) {
        let alert = sheets.firstMatch
        let ok = alert.buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: 10), "the alert has no OK button", file: file, line: line)
        ok.click()
        XCTAssertTrue(waitUntilDisappears(alert, timeout: 10), "the alert stayed open after OK",
                      file: file, line: line)
    }

    /// Keeps a window screenshot in the result bundle.
    @MainActor
    func keepScreenshot(_ name: String, in testCase: XCTestCase) {
        let shot = XCTAttachment(screenshot: windows.firstMatch.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        testCase.add(shot)
    }
}
