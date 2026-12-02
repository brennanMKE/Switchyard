// 0611MapLabelsUITests.swift
//
// #0611 (umbrella #0605, guide §11 decision 50): the map's lane labels are
// horizontal, each beside its own lane's leader on its own line of a
// staircase descending left to right; each ref name is printed once; the
// legend explains the dashed remote-only lane. On the switch fixture
// (make-switch-fixture.sh): switch-main with origin/switch-main folded in,
// switch-feature, unmerged-topic, and origin/remote-topic with no local
// branch -- a dashed lane. One class per appearance, one launch each
// (#0606's note on why); Dark is `-uiTestDarkAppearance`.

import AppKit
import XCTest

class Spike0611MapLabelsSupport: XCTestCase {
    @MainActor
    func checkLabels(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestRepository", UITestSwitchFixture.repositoryPath, "-uiTestRealSurfaces"]
            + (dark ? ["-uiTestDarkAppearance"] : [])
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 60), "the app opened no window")
        let appearance = dark ? "dark" : "light"

        // The remote-only lane's label sits beside its leader, above its tip.
        let remoteLabel = app.staticTexts.matching(NSPredicate(
            format: "label == %@ OR value == %@", "Lane origin/remote-topic", "Lane origin/remote-topic")).firstMatch
        XCTAssertTrue(remoteLabel.waitForExistence(timeout: 30), "no lane label for origin/remote-topic")
        let node = app.historyRows(containing: "remote topic commit").firstMatch
        XCTAssertTrue(node.waitForExistence(timeout: 10), "no node for remote topic commit")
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

        // The legend, on the window's background in either appearance.
        let legend = window.descendants(matching: .any).matching(identifier: "map-legend").firstMatch
        XCTAssertTrue(legend.waitForExistence(timeout: 10), "no legend for the dashed remote-only lane")
        XCTAssertTrue(legend.label.contains("remote only"), "the legend reads “\(legend.label)”")
        let shot = window.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "0611-map-labels-\(appearance)"
        attachment.lifetime = .keepAlways
        add(attachment)
        let luminance = meanLuminance(of: shot, window: window.frame, rect: legend.frame.insetBy(dx: 2, dy: 2))
        if dark {
            XCTAssertLessThan(luminance, 0.4, "the legend is light in Dark mode (luminance \(luminance))")
        } else {
            XCTAssertGreaterThan(luminance, 0.6, "the legend is dark in Light mode (luminance \(luminance))")
        }
    }

    /// A static text's string: macOS puts it in `value` or `label` (#0656).
    @MainActor
    func text(_ element: XCUIElement) -> String {
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }

    /// Mean Rec. 709 luminance (0 black … 1 white) of `rect`, in screen
    /// points, inside a screenshot of the window whose frame is `window`.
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
}

final class Spike0611MapLabelsLightUITests: Spike0611MapLabelsSupport {
    @MainActor
    func testMapLabelsInLight() { checkLabels(dark: false) }
}

final class Spike0611MapLabelsDarkUITests: Spike0611MapLabelsSupport {
    @MainActor
    func testMapLabelsInDark() { checkLabels(dark: true) }
}
