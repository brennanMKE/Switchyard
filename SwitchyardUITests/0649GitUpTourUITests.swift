// 0649GitUpTourUITests.swift
//
// #0649 (umbrella #0637, split from #0638): GitUp photographed on the same
// tour repository as #0638's Switchyard tour, in Light and in Dark, so the
// two can be compared screen for screen. scripts/run-ui-tests-vm.sh installs
// the host's GitUp.app in the guest's /Applications; this class drives the
// installed binary by bundle id. GitUp is GPLv3: nothing here comes from its
// source — every step is something a person does in its window.
//
// Each attachment is named `tour-<screen>`, where <screen> is the Switchyard
// screen it is compared with; scripts/screenshot-tour-vm.sh writes them to
// <output>/gitup-{light,dark}/NN-name.png. GitUp follows the system
// appearance (its Theme preference is `systemTheme`), so Dark is the guest's
// session appearance, which scripts/run-ui-tests-vm.sh switches with
// scripts/uitest-fixtures/set-appearance.c before the runner starts (#0670:
// `defaults write -g AppleInterfaceStyle Dark` from here left GitUp Light).
// Each appearance runs in its own fresh clone, and the first capture's
// luminance proves which one GitUp drew.
//
// Unmeasured until the first VM run (milestone end): the element types of
// GitUp's Map / Commit / Stashes control, whether F folds the selected
// commit while the map has focus, and the menu title of Quick View. The
// first attachment, `gitup-hierarchy`, is the window's accessibility tree,
// so a wrong step is repaired from that run's own evidence. No text is
// typed into the map except F: on 2026-11-30 a typed search went to the
// map's single-key shortcuts.

import AppKit
import XCTest

class Spike0649GitUpTourSupport: XCTestCase {
    /// The screens GitUp has, named after #0638's — scripts/screenshot-tour-vm.sh's
    /// GITUP_SCREENS.
    enum Screen: String, CaseIterable {
        case map = "01-map"
        case unstagedDiff = "02-unstaged-diff"
        case stagedDiffAndComposer = "03-staged-diff-and-composer"
        case stashes = "06-sidebar-stashes-and-tags"
        case quickView = "08-commit-bubble-and-detail"
        case mapAfterFixup = "10-map-after-fixup"
        case mapAfterUndo = "11-map-after-undo"
        case conflict = "13-conflict-header"
    }

    /// GitUp's three modes, left to right in its toolbar.
    enum Mode: Int {
        case map = 0, commit = 1, stashes = 2
    }

    static let bundleIdentifier = "co.gitup.mac"
    static let appPath = "/Applications/GitUp.app"

    var captured: [Screen] = []

    /// Runs a tool in the guest and returns its exit status and output.
    @discardableResult
    func shell(_ tool: String, _ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, "could not launch \(tool): \(error)")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// GitUp's preferences as measured on the host on 2026-12-01
    /// (`defaults read co.gitup.mac`): past its first launch, help overlays
    /// already shown, no Sparkle prompt. The appearance is not set here —
    /// #0670: a global default written by the runner never reached GitUp.
    func prepareDefaults() {
        let domain = Self.bundleIdentifier
        let settings: [[String]] = [
            ["FirstLaunch", "-bool", "NO"],
            ["GIRemappingExplanationShownUserDefaultKey", "-bool", "YES"],
            ["HelpShown_MAP", "-int", "4"],
            ["HelpShown_COMMIT", "-int", "2"],
            ["HelpShown_QUICKVIEW", "-int", "1"],
            ["LastVersion", "-string", "1058"],
            ["SUHasLaunchedBefore", "-bool", "YES"],
            ["SUEnableAutomaticChecks", "-bool", "NO"],
            ["SUSendProfileInfo", "-bool", "NO"],
            ["Theme", "-string", "systemTheme"],
        ]
        for setting in settings {
            shell("/usr/bin/defaults", ["write", domain] + setting)
        }
    }

    /// Keeps `window`'s screenshot as `tour-<screen>`.
    @MainActor
    func capture(_ screen: Screen, _ window: XCUIElement) {
        let shot = XCTAttachment(screenshot: window.screenshot())
        shot.name = "tour-\(screen.rawValue)"
        shot.lifetime = .keepAlways
        add(shot)
        captured.append(screen)
    }

    /// Gives GitUp a moment to redraw after a click or a change on disk. Not
    /// a timing assertion: the worst a short pause costs is a half-drawn
    /// picture.
    func settle() { sleep(3) }

    /// Clicks GitUp's Map, Commit or Stashes control in the toolbar.
    @MainActor
    func show(_ mode: Mode, _ window: XCUIElement) {
        let queries = [
            window.toolbars.radioButtons,
            window.toolbars.segmentedControls.buttons,
            window.segmentedControls.firstMatch.buttons,
            window.radioGroups.firstMatch.radioButtons,
        ]
        for query in queries where query.count >= 3 {
            query.element(boundBy: mode.rawValue).click()
            settle()
            return
        }
        XCTFail("found no three-way mode control for \(mode) — see the gitup-hierarchy attachment")
    }

    /// Clicks the first file-list row titled `name`.
    @MainActor
    func clickFile(_ name: String, _ window: XCUIElement) -> Bool {
        let byLabel = NSPredicate(format: "label == %@ OR value == %@", name, name)
        for query in [window.tables.staticTexts, window.outlines.staticTexts, window.staticTexts] {
            let text = query.matching(byLabel).firstMatch
            if text.exists {
                text.click()
                settle()
                return true
            }
        }
        XCTFail("no file row named \(name)")
        return false
    }

    /// Chooses the first menu-bar item whose title contains `title`; false
    /// when no menu has one.
    @MainActor
    func chooseMenuItem(containing title: String, _ app: XCUIApplication) -> Bool {
        let byTitle = NSPredicate(format: "title CONTAINS[c] %@", title)
        let bar = app.menuBars.firstMatch
        let count = bar.menuBarItems.count
        guard count > 1 else { return false }
        for index in 1..<count {
            let menu = bar.menuBarItems.element(boundBy: index)
            menu.click()
            let item = menu.menuItems.matching(byTitle).firstMatch
            if item.waitForExistence(timeout: 2), item.isEnabled {
                item.click()
                settle()
                return true
            }
            app.typeKey(.escape, modifierFlags: [])
        }
        return false
    }

    /// #0667: GitUp opens with an app-modal "Install GitUp command line
    /// tool?" alert — measured in the M10 tour's `gitup-hierarchy`: a Dialog
    /// holding a `supression-checkbox` CheckBox titled "Don’t ask again"
    /// (value 0) and "Not Now" / "Install" buttons, with the main window
    /// Disabled under it. Every step behind it went nowhere. Ticks Don't ask
    /// again, chooses Not Now, and asserts the alert is gone; does nothing
    /// when no alert comes up.
    ///
    /// #0669: not `window.isEnabled` — an AppKit window has no AXEnabled, so
    /// XCUITest reports every window Disabled, usable or not (Switchyard's own
    /// main window reads Disabled in its hierarchies too).
    @MainActor
    func dismissInstallToolAlert(_ app: XCUIApplication, _ window: XCUIElement) {
        let alert = app.dialogs.firstMatch
        let notNow = alert.buttons["Not Now"]
        guard notNow.waitForExistence(timeout: 15) else { return }
        let dontAsk = alert.checkBoxes["supression-checkbox"]
        if dontAsk.exists, (dontAsk.value as? Int) == 0 {
            dontAsk.click()
        }
        notNow.click()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: alert)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed,
                       "GitUp's Install command line tool alert stayed open")
        settle()
        XCTAssertFalse(app.dialogs.firstMatch.exists, "a dialog is still open after Not Now — see gitup-hierarchy")
    }

    /// #0669: GitUp's map opens with no commit selected, and F and Space act
    /// on the selection — so both went nowhere in the M10 run. The map draws
    /// no accessibility element per commit, so the tip is clicked where every
    /// M10 capture (tour-01, tour-08, tour-10, Light and Dark, 900×600
    /// window) draws it: the HEAD badge on the first-parent column, 30 pt
    /// from the window's left edge and 230 pt from its top.
    static let tipInWindow = CGVector(dx: 30, dy: 230)

    /// Selects the tour's tip commit in the map.
    @MainActor
    func selectTip(_ window: XCUIElement) {
        window.coordinate(withNormalizedOffset: .zero).withOffset(Self.tipInWindow).click()
        settle()
    }

    /// #0670: GitUp's map background, sampled where no M10 capture draws a
    /// lane, label or notification — the window from 50% to 80% of its width
    /// and 50% to 70% of its height. White in Light; the Dark run's must be dark.
    @MainActor
    func assertAppearance(dark: Bool, _ window: XCUIElement) {
        let frame = window.frame
        let strip = CGRect(x: frame.minX + frame.width * 0.50, y: frame.minY + frame.height * 0.50,
                           width: frame.width * 0.30, height: frame.height * 0.20)
        let luminance = meanLuminance(of: window.screenshot(), window: frame, rect: strip)
        if dark {
            XCTAssertLessThan(luminance, 0.45, "GitUp's map is light in the Dark run (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.55, "GitUp's map is dark in the Light run (luminance \(luminance))")
        }
    }

    /// Mean Rec. 709 luminance (0 black … 1 white) of `rect`, in screen
    /// points, inside a screenshot of the window whose frame is `window` —
    /// the same measure as #0606's Dark spikes.
    @MainActor
    func meanLuminance(of shot: XCUIScreenshot, window: CGRect, rect: CGRect) -> Double {
        guard let image = shot.image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return -1 }
        let scale = CGFloat(image.width) / window.width
        let pixels = CGRect(x: (rect.minX - window.minX) * scale, y: (rect.minY - window.minY) * scale,
                            width: rect.width * scale, height: rect.height * scale).integral
        guard let crop = image.cropping(to: pixels), let bitmap = Optional(NSBitmapImageRep(cgImage: crop)),
              bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else { return -1 }
        var total = 0.0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
                total += 0.2126 * Double(color?.redComponent ?? 0) + 0.7152 * Double(color?.greenComponent ?? 0)
                    + 0.0722 * Double(color?.blueComponent ?? 0)
            }
        }
        return total / Double(bitmap.pixelsWide * bitmap.pixelsHigh)
    }

    @MainActor
    func runTour(dark: Bool) {
        continueAfterFailure = true
        let path = TourFixture.repositoryPath()
        let repo = GitRepo(path: path)
        let tip = repo.oid("HEAD")
        let parent = repo.oid("HEAD~1")
        let grandparent = repo.oid("HEAD~2")
        XCTAssertEqual(repo.message(of: "HEAD"), TourFixture.tipSubject, "the tour fixture is not at \(path)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: Self.appPath), "GitUp is not installed in the guest")

        prepareDefaults()
        let opened = shell("/usr/bin/open", ["-a", Self.appPath, path])
        XCTAssertEqual(opened.status, 0, "open -a GitUp failed: \(opened.output)")
        let app = XCUIApplication(bundleIdentifier: Self.bundleIdentifier)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "GitUp never came to the front")
        app.activate()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 60), "GitUp opened no window")
        settle()
        dismissInstallToolAlert(app, window)

        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "gitup-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)

        // 01: the map, HEAD selected, as GitUp opens a repository.
        capture(.map, window)
        assertAppearance(dark: dark, window)

        // 02: the Commit view, the unstaged file's diff.
        show(.commit, window)
        _ = clickFile(TourFixture.unstaged, window)
        capture(.unstagedDiff, window)

        // 03: the staged file's diff, and a message in the composer — the
        // lowest text view, typed into only once it has focus.
        _ = clickFile(TourFixture.staged, window)
        let editor = window.textViews.allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }
        if let editor {
            editor.click()
            if editor.value(forKey: "hasKeyboardFocus") as? Bool == true {
                editor.typeText("Tighten the agent guide wording")
            } else {
                XCTFail("the commit message editor did not take focus")
            }
        } else {
            XCTFail("no commit message editor")
        }
        capture(.stagedDiffAndComposer, window)

        // 06: the Stashes view, listing "tour stash".
        show(.stashes, window)
        XCTAssertTrue(app.text(containing: "tour stash").waitForExistence(timeout: 30), "no “tour stash” in Stashes")
        capture(.stashes, window)

        // Switchyard's tour stashes the working copy here (its screen 07);
        // the same state for GitUp, made with git — GitUp has no stash sheet.
        let stashed = repo.run(["stash", "push", "-m", "tour working copy"])
        XCTAssertEqual(stashed.status, 0, "git stash failed: \(stashed.stderr)")
        XCTAssertTrue(repo.wait { repo.isClean() }, "the stash left the tree dirty: \(repo.porcelain())")

        // 08: Quick View of the selected tip, then back to the map.
        // #0667: no menu in the M10 run's gitup-hierarchy (GitUp, File, Edit,
        // Repository, Remotes, View, Window, Help) has a Quick View item, so
        // when none is found the map gets Space, tried as GitUp's Quick View
        // key. Not measured: the next run's `tour-08` capture shows whether
        // it opened, and its hierarchy is the evidence to repair from.
        show(.map, window)
        selectTip(window)
        if !chooseMenuItem(containing: "Quick View", app) {
            window.typeKey(" ", modifierFlags: [])
            settle()
        }
        capture(.quickView, window)
        app.typeKey(.escape, modifierFlags: [])
        settle()

        // 10: F folds the selected tip into its parent.
        show(.map, window)
        selectTip(window)
        window.typeKey("f", modifierFlags: [])
        XCTAssertTrue(
            repo.wait { repo.oid("HEAD") != tip && repo.parents(of: "HEAD") == [grandparent] },
            "F did not fold the tip into its parent")
        XCTAssertEqual(repo.message(of: "HEAD"), TourFixture.addSubject, "the fixup did not keep the parent's message")
        settle()
        capture(.mapAfterFixup, window)

        // 11: ⌘Z puts both commits back.
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(repo.wait { repo.oid("HEAD") == tip && repo.oid("HEAD~1") == parent },
                      "⌘Z did not restore the tip")
        settle()
        capture(.mapAfterUndo, window)

        // 13: the conflicting branch merged with git (GitUp's merge is a
        // drag, unmeasured), so GitUp shows the same stopped merge as
        // Switchyard's header does — in its Commit view.
        let merged = repo.run(["merge", "--no-edit", "tour-conflict"])
        XCTAssertNotEqual(merged.status, 0, "the merge did not stop on a conflict")
        XCTAssertTrue(repo.wait { repo.isMidMerge() }, "no merge in progress: MERGE_HEAD never appeared")
        XCTAssertEqual(repo.conflictedPaths(), ["TOUR.md"])
        app.activate()
        show(.commit, window)
        capture(.conflict, window)

        XCTAssertEqual(captured, Screen.allCases, "the tour skipped or reordered a screen")
        app.terminate()
    }
}

final class Spike0649GitUpTourLightUITests: Spike0649GitUpTourSupport {
    @MainActor
    func testGitUpTourInLight() { runTour(dark: false) }
}

final class Spike0649GitUpTourDarkUITests: Spike0649GitUpTourSupport {
    @MainActor
    func testGitUpTourInDark() { runTour(dark: true) }
}
