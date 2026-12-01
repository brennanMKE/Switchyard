// BranchColorContrastTests.swift — lane colours and diff tints are legible
// in Light and Dark (#0639)
//
// Every colour is resolved through its real dynamic `NSColor` under the
// Aqua and Dark Aqua appearances, against the system's own window
// background and label colours resolved the same way, and its WCAG 2.x
// contrast ratio computed. Thresholds: 3:1 for a lane (WCAG 1.4.11,
// non-text), 4.5:1 for primary text over a tint (AA), 3:1 for the
// secondary line numbers over a line tint.

import AppKit
import Testing
@testable import YardUI

private struct RGBA { var r, g, b, a: Double }

private func resolve(_ color: NSColor, dark: Bool) -> RGBA {
    var out = RGBA(r: 0, g: 0, b: 0, a: 0)
    NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
        let c = color.usingColorSpace(.sRGB)!
        out = RGBA(r: c.redComponent, g: c.greenComponent, b: c.blueComponent, a: c.alphaComponent)
    }
    return out
}

/// `top` composited over an opaque `bottom`.
private func over(_ top: RGBA, _ bottom: RGBA) -> RGBA {
    func mix(_ t: Double, _ b: Double) -> Double { top.a * t + (1 - top.a) * b }
    return RGBA(r: mix(top.r, bottom.r), g: mix(top.g, bottom.g), b: mix(top.b, bottom.b), a: 1)
}

private func luminance(_ c: RGBA) -> Double {
    func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
}

private func contrast(_ a: RGBA, _ b: RGBA) -> Double {
    let la = luminance(a), lb = luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}

private let appearances = [false, true]
private func name(_ dark: Bool) -> String { dark ? "Dark" : "Light" }

@Test(arguments: appearances)
func everyLaneColourStandsThreeToOneAgainstTheWindowBackground(dark: Bool) {
    let background = resolve(.windowBackgroundColor, dark: dark)
    #expect(BranchColor.entries.count == BranchColor.palette.count)
    for (index, entry) in BranchColor.entries.enumerated() {
        let ratio = contrast(resolve(entry.nsColor, dark: dark), background)
        #expect(ratio >= 3, "lane \(index) in \(name(dark)): \(ratio)")
    }
}

@Test
func aLaneColourResolvesToItsOwnLightAndDarkValue() {
    // The dynamic provider picks `light` under Aqua and `dark` under Dark
    // Aqua -- not one value for both, and not the other way round.
    for entry in BranchColor.entries {
        let light = resolve(entry.nsColor, dark: false), dark = resolve(entry.nsColor, dark: true)
        #expect(Int((light.r * 255).rounded()) == Int((entry.light >> 16) & 0xFF))
        #expect(Int((light.b * 255).rounded()) == Int(entry.light & 0xFF))
        #expect(Int((dark.r * 255).rounded()) == Int((entry.dark >> 16) & 0xFF))
        #expect(Int((dark.b * 255).rounded()) == Int(entry.dark & 0xFF))
    }
}

@Test(arguments: appearances)
func primaryTextOverEveryDiffTintMeetsAA(dark: Bool) {
    let label = resolve(.labelColor, dark: dark)
    for (tintName, tint) in [("addedLine", DiffTint.addedLine), ("removedLine", DiffTint.removedLine),
                             ("addedWord", DiffTint.addedWord), ("removedWord", DiffTint.removedWord)] {
        let background = resolve(tint.nsColor, dark: dark)
        let ratio = contrast(over(label, background), background)
        #expect(ratio >= 4.5, "\(tintName) in \(name(dark)): \(ratio)")
    }
}

@Test(arguments: appearances)
func lineNumbersOverALineTintStandThreeToOne(dark: Bool) {
    let secondary = resolve(.secondaryLabelColor, dark: dark)
    for (tintName, tint) in [("addedLine", DiffTint.addedLine), ("removedLine", DiffTint.removedLine)] {
        let background = resolve(tint.nsColor, dark: dark)
        let ratio = contrast(over(secondary, background), background)
        #expect(ratio >= 3, "\(tintName) in \(name(dark)): \(ratio)")
    }
}

@Test(arguments: appearances)
func aLineTintIsVisibleAndAChangedWordStandsOutOfIt(dark: Bool) {
    // Legible is not enough: a tint equal to the background marks nothing.
    // 1.1:1 against the window is the faintest the line tints measure
    // (light added line, 1.12); a word tint is at least 1.2:1 against its
    // own line tint.
    let window = resolve(.windowBackgroundColor, dark: dark)
    for (line, word) in [(DiffTint.addedLine, DiffTint.addedWord), (DiffTint.removedLine, DiffTint.removedWord)] {
        let lineColor = resolve(line.nsColor, dark: dark), wordColor = resolve(word.nsColor, dark: dark)
        #expect(contrast(lineColor, window) >= 1.1, "line tint in \(name(dark))")
        #expect(contrast(wordColor, lineColor) >= 1.2, "word tint in \(name(dark))")
    }
}
