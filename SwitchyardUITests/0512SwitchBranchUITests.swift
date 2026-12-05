import AppKit
import XCTest

/// #0512: switching branches from the sidebar (guide §11 decision 38).
/// A double-click on a branch whose checkout would overwrite a local change
/// asks, and Stash Changes and Switch switches; Edit ▸ Undo Switch Branch
/// switches back. Delete Branch… on an unmerged branch asks twice; Undo
/// brings it back. Delete Tag… removes a tag. Check Out as Local Branch on a
/// remote branch switches to a new tracking branch, and the Commit menu's
/// Check Out (Detached) detaches.
///
/// #0692 (from #0611): before any action, the map's lane labels are
/// horizontal, each beside its own lane's leader on its own line of a
/// staircase descending left to right; each ref name is printed once; the
/// legend explains the dashed remote-only lane. The label text and folding
/// are `BranchMapLabels`, unit-tested in `BranchMapLabelsTests`; this checks
/// where the window draws them.
final class Spike0512SwitchBranchUITests: XCTestCase {
    @MainActor
    func testSwitchCheckOutAndDelete() {
        let app = XCUIApplication()
        app.launchWithSwitchFixture()
        let window = app.windows.firstMatch

        let onMain = app.header(beginningWith: "On branch \(UITestSwitchFixture.main)")
        XCTAssertTrue(onMain.waitFast(timeout: 30), "the header does not show switch-main")
        checkMapLabels(app, window: window)

        // Switch by double-click: the local edit is in the way, so it asks.
        let feature = app.sidebarRow(named: UITestSwitchFixture.feature)
        XCTAssertTrue(feature.waitFast(timeout: 30), "no sidebar row for switch-feature")
        feature.doubleClick()
        let stashAndSwitch = window.buttons["Stash Changes and Switch"]
        XCTAssertTrue(stashAndSwitch.waitFast(timeout: 30),
                      "switching over a local change did not offer Stash Changes and Switch")
        let blocked = XCTAttachment(screenshot: window.screenshot())
        blocked.name = "switch-blocked"
        blocked.lifetime = .keepAlways
        add(blocked)
        stashAndSwitch.click()
        let onFeature = app.header(beginningWith: "On branch \(UITestSwitchFixture.feature)")
        XCTAssertTrue(onFeature.waitFast(timeout: 30), "Stash Changes and Switch did not switch")
        XCTAssertTrue(app.sidebarRow(named: UITestSwitchFixture.stashMessage).waitFast(timeout: 30),
                      "the stash the switch made is not in the Stashes list")
        let switched = XCTAttachment(screenshot: window.screenshot())
        switched.name = "switched"
        switched.lifetime = .keepAlways
        add(switched)

        app.menuBars.menuBarItems["Edit"].click()
        let undoSwitch = app.menuBars.menuItems["Undo Switch Branch"]
        XCTAssertTrue(undoSwitch.waitFast(timeout: 10), "the Edit menu offers no Undo Switch Branch")
        undoSwitch.click()
        XCTAssertTrue(onMain.waitFast(timeout: 30), "Undo Switch Branch did not switch back")

        // Delete Branch… on an unmerged branch asks, then asks again.
        let unmerged = app.sidebarRow(named: UITestSwitchFixture.unmerged)
        XCTAssertTrue(unmerged.waitFast(timeout: 10), "no sidebar row for unmerged-topic")
        unmerged.rightClick()
        let deleteBranch = app.menuItems["Delete Branch…"]
        XCTAssertTrue(deleteBranch.waitFast(timeout: 10), "the branch row's menu has no Delete Branch…")
        deleteBranch.click()
        let confirm = window.buttons.matching(
            NSPredicate(format: "label == 'Delete Branch' OR title == 'Delete Branch'")).firstMatch
        XCTAssertTrue(confirm.waitFast(timeout: 10), "Delete Branch… asked nothing")
        confirm.click()
        let force = window.buttons.matching(NSPredicate(
            format: "label == 'Delete Unmerged Branch' OR title == 'Delete Unmerged Branch'")).firstMatch
        XCTAssertTrue(force.waitFast(timeout: 30), "an unmerged branch was not asked about twice")
        force.click()
        XCTAssertTrue(app.waitUntilDisappears(unmerged, timeout: 30), "the unmerged branch was not deleted")
        app.menuBars.menuBarItems["Edit"].click()
        let undoDelete = app.menuBars.menuItems["Undo Delete Branch"]
        XCTAssertTrue(undoDelete.waitFast(timeout: 10), "the Edit menu offers no Undo Delete Branch")
        undoDelete.click()
        XCTAssertTrue(unmerged.waitFast(timeout: 30), "Undo Delete Branch did not bring it back")

        // Delete Tag…, found through the filter (Tags starts collapsed).
        let filter = app.sidebarFilterField()
        XCTAssertTrue(filter.waitFast(timeout: 10), "no sidebar filter field")
        filter.tap()
        filter.typeText(UITestSwitchFixture.tag)
        let tag = app.sidebarRow(named: UITestSwitchFixture.tag)
        XCTAssertTrue(tag.waitFast(timeout: 10), "the filter did not surface the tag")
        tag.rightClick()
        let deleteTag = app.menuItems["Delete Tag…"]
        XCTAssertTrue(deleteTag.waitFast(timeout: 10), "the tag row's menu has no Delete Tag…")
        deleteTag.click()
        let confirmTag = window.buttons.matching(
            NSPredicate(format: "label == 'Delete Tag' OR title == 'Delete Tag'")).firstMatch
        XCTAssertTrue(confirmTag.waitFast(timeout: 10), "Delete Tag… asked nothing")
        confirmTag.click()
        XCTAssertTrue(app.waitUntilDisappears(tag, timeout: 30), "the tag was not deleted")

        // Check Out as Local Branch, through the filter (Remotes starts collapsed).
        filter.tap()
        app.typeKey("a", modifierFlags: .command)
        filter.typeText(UITestSwitchFixture.remoteBranch)
        let remote = app.sidebarRow(named: UITestSwitchFixture.remoteBranch)
        XCTAssertTrue(remote.waitFast(timeout: 10), "the filter did not surface origin/remote-topic")
        remote.rightClick()
        let checkOut = app.menuItems["Check Out as Local Branch"]
        XCTAssertTrue(checkOut.waitFast(timeout: 10), "the remote row's menu has no Check Out as Local Branch")
        checkOut.click()
        XCTAssertTrue(app.header(beginningWith: "On branch \(UITestSwitchFixture.remoteLocal)")
                        .waitFast(timeout: 30),
                      "Check Out as Local Branch did not switch to remote-topic")
        filter.tap()
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(.delete, modifierFlags: [])

        // The Commit menu's Check Out (Detached) on the base commit.
        let base = app.historyRows(containing: UITestSwitchFixture.baseSubject).firstMatch
        XCTAssertTrue(base.waitFast(timeout: 30), "no History row for the base commit")
        base.tap()
        app.menuBars.menuBarItems["Commit"].click()
        let detach = app.menuBars.menuItems["Check Out (Detached)"]
        XCTAssertTrue(detach.waitFast(timeout: 10), "the Commit menu has no Check Out (Detached)")
        detach.click()
        XCTAssertTrue(app.header(beginningWith: "Detached HEAD at").waitFast(timeout: 30),
                      "Check Out (Detached) did not detach")
        let detached = XCTAttachment(screenshot: window.screenshot())
        detached.name = "detached"
        detached.lifetime = .keepAlways
        add(detached)
    }

    /// #0611: the lane labels and the legend, on the switch fixture as it
    /// launches (switch-main with origin/switch-main folded in,
    /// switch-feature, unmerged-topic, and origin/remote-topic with no local
    /// branch -- a dashed lane).
    @MainActor
    private func checkMapLabels(_ app: XCUIApplication, window: XCUIElement) {
        // The remote-only lane's label sits beside its leader, above its tip.
        let remoteLabel = app.staticTexts.matching(NSPredicate(
            format: "label == %@ OR value == %@", "Lane origin/remote-topic", "Lane origin/remote-topic")).firstMatch
        XCTAssertTrue(remoteLabel.waitFast(timeout: 30), "no lane label for origin/remote-topic")
        let node = app.historyRows(containing: "remote topic commit").firstMatch
        XCTAssertTrue(node.waitFast(timeout: 10), "no node for remote topic commit")
        let offset = remoteLabel.frame.minX - node.frame.midX
        XCTAssertTrue(offset >= 2 && offset <= 8,
                      "the label does not start just right of its lane (label \(remoteLabel.frame), node \(node.frame))")
        XCTAssertLessThanOrEqual(remoteLabel.frame.maxY, node.frame.minY, "the label is not above its tip")
        XCTAssertLessThanOrEqual(remoteLabel.frame.height, 20, "the label is not one horizontal line")

        // Every lane label on its own line, descending left to right.
        // #0656: a SwiftUI `Text` on macOS carries its accessibility label
        // in `value` and leaves `label` empty (the VM found no element whose
        // `label` begins "Lane "), so match either. Scoped to static texts,
        // whose values are strings (#0399: string operators over `.any`
        // throw on numeric values).
        let laneLabels = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH 'Lane ' OR value BEGINSWITH 'Lane '")).allElementsBoundByIndex
        let labels = laneLabels.map(\.frame).sorted { $0.minX < $1.minX }
        XCTAssertGreaterThanOrEqual(labels.count, 4, "expected four lane labels, found \(labels)")
        for (left, right) in zip(labels, labels.dropFirst()) {
            XCTAssertGreaterThan(right.minY, left.minY + 8, "labels are not a descending staircase: \(labels)")
        }

        // Each ref name once: origin/switch-main folds into switch-main's
        // label, and no other label names it.
        let names = laneLabels.map { text($0) }
        let naming = names.filter { $0.contains("origin/switch-main") }
        XCTAssertEqual(naming.count, 1, "origin/switch-main is named by \(naming.count) lane labels: \(names)")

        // The legend, on the window's (Light) background.
        let legend = window.descendants(matching: .any).matching(identifier: "map-legend").firstMatch
        XCTAssertTrue(legend.waitFast(timeout: 10), "no legend for the dashed remote-only lane")
        XCTAssertTrue(legend.label.contains("remote only"), "the legend reads “\(legend.label)”")
        let shot = window.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "0611-map-labels-light"
        attachment.lifetime = .keepAlways
        add(attachment)
        let luminance = meanLuminance(of: shot, window: window.frame, rect: legend.frame.insetBy(dx: 2, dy: 2))
        XCTAssertGreaterThan(luminance, 0.6, "the legend is dark in Light mode (luminance \(luminance))")
    }

    /// A static text's string: macOS puts it in `value` or `label` (#0656).
    @MainActor
    private func text(_ element: XCUIElement) -> String {
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }

    /// Mean Rec. 709 luminance (0 black … 1 white) of `rect`, in screen
    /// points, inside a screenshot of the window whose frame is `window`.
    @MainActor
    private func meanLuminance(of shot: XCUIScreenshot, window: CGRect, rect: CGRect) -> Double {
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
}
