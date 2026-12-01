// 0616RepeatFixupUITests.swift
//
// #0616 (umbrella #0612, guide §11 decision 50): after Fixup with Parent the
// folded commit stays selected and in view, so the same key folds the next
// one (Brennan's habit, #0601: a good first commit, then "wip" commits
// folded one at a time). The fixture's "stack" has "stack one" with three
// commits above it; pressing the key three times from "stack tip" must leave
// "stack one" alone on the branch, with every commit's files and its own
// message. Each fold is checked against git and the bubble's subject, then
// three Edit ▸ Undo Fixup steps walk back to the original stack. ⌥⌘F runs in
// Light and bare F in Dark — separate classes, because a second launch in
// one session opens no window (#0606).

import AppKit
import XCTest

class Spike0616RepeatFixupSupport: Spike0606CommitBubbleSupport {
    /// Launches on `copy`, selects "stack tip", then presses `press` three
    /// times — waiting for each fold to land and the bubble to name the
    /// folded commit before the next — and undoes all three.
    @MainActor
    func checkRepeatedFixup(copy: String, dark: Bool, press: (XCUIApplication) -> Void) {
        let repo = GitRepo(path: HistoryFixture.path(copy))
        let before = GitStateSnapshot(repo)
        let beforeGraph = repo.graph("stack")
        let base = repo.oid("stack~4")
        let tipTree = repo.treeOid("stack")
        XCTAssertEqual(repo.headBranch(), "stack", "the fixture copy is not on stack")

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", HistoryFixture.path(copy), "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 60), "the app opened no window")

        app.selectHistoryRow(subject: HistoryFixture.stackTip)
        let subject = app.staticTexts["map-bubble-subject"]

        // Each press folds the selected commit into its parent; the folded
        // commit keeps the parent's subject and must be the new selection.
        let survivors = [HistoryFixture.stackSplit, HistoryFixture.stackTwo, HistoryFixture.stackOne]
        var landed: [String] = [repo.oid("stack")]
        for (step, survivor) in survivors.enumerated() {
            let previous = landed[step]
            press(app)
            XCTAssertTrue(
                repo.wait { repo.oid("stack") != previous && repo.headBranch() == "stack"
                    && repo.subjects("stack").first == survivor
                    && repo.oid("stack~\(3 - step)") == base },
                "fold \(step + 1) never landed on “\(survivor)” — before:\n\(beforeGraph)\nafter:\n\(repo.graph("stack"))")
            landed.append(repo.oid("stack"))
            let followed = NSPredicate { _, _ in self.text(subject) == survivor }
            XCTAssertEqual(
                XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: followed, object: nil)], timeout: 15),
                .completed,
                "after fold \(step + 1) the bubble names “\(self.text(subject))”, not the folded “\(survivor)”")
            XCTAssertTrue(subject.isHittable, "after fold \(step + 1) the folded commit's bubble is not in view")
        }

        // One commit remains above the base: the good one, with every file.
        XCTAssertEqual(repo.parents(of: "stack"), [base], "more than one commit is left on stack")
        XCTAssertEqual(repo.message(of: "stack"), HistoryFixture.stackOne, "the good commit's message changed")
        XCTAssertEqual(repo.treeOid("stack"), tipTree, "the folds changed the tree")
        XCTAssertEqual(repo.porcelain(), "")
        app.keepScreenshot(dark ? "0616-folded-dark" : "0616-folded-light", in: self)

        // Three undo steps, one per fold, each back to the state before it.
        for step in stride(from: 2, through: 0, by: -1) {
            app.chooseEditMenuItem("Undo Fixup")
            XCTAssertTrue(repo.wait { repo.oid("stack") == landed[step] },
                          "Undo Fixup did not return stack to fold \(step)'s state:\n\(repo.graph("stack"))")
        }
        repo.assertRestored(to: before, "three Undo Fixup steps did not restore stack")
    }
}

final class Spike0616RepeatFixupMenuLightUITests: Spike0616RepeatFixupSupport {
    @MainActor
    func testOptionCommandFThreeTimesFoldsTheStackIntoItsFirstCommit() {
        checkRepeatedFixup(copy: "repeat-fixup-menu", dark: false) { app in
            app.typeKey("f", modifierFlags: [.command, .option])
        }
    }
}

final class Spike0616RepeatFixupKeyDarkUITests: Spike0616RepeatFixupSupport {
    @MainActor
    func testBareFThreeTimesFoldsTheStackIntoItsFirstCommit() {
        checkRepeatedFixup(copy: "repeat-fixup-key", dark: true) { app in
            app.typeKey("f", modifierFlags: [])
        }
    }
}
