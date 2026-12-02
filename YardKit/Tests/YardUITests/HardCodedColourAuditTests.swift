// HardCodedColourAuditTests.swift
//
// #0640 (umbrella #0637, guide §11 decision 50): no YardUI source spells a
// colour that does not adapt to Light and Dark. A colour is either a system
// semantic colour (.primary, .secondary, .accentColor, .orange, .gray,
// Color(nsColor: .separatorColor), .background, …) or a `PaletteColor`
// with a chosen light and dark value (#0639, BranchColors.swift). The scan
// is textual on purpose: it reads every `.swift` file under
// Sources/YardUI, so a new view cannot opt out by not being instantiated.

import Foundation
import Testing

struct HardCodedColourAuditTests {
    /// One forbidden spelling: a name for the failure message and the
    /// pattern that finds it on a line with its `//` comment removed.
    struct Rule: Sendable {
        let name: String
        let pattern: String
    }

    /// The forbidden forms. A fixed-opacity tint is caught by its base:
    /// `.black.opacity(0.18)` hits `.black`, while
    /// `Color.accentColor.opacity(0.25)` is an adaptive base and passes.
    static let rules: [Rule] = [
        Rule(name: ".black", pattern: #"\.black\b"#),
        Rule(name: ".white", pattern: #"\.white\b"#),
        Rule(name: ".darkGray / .lightGray", pattern: #"\.(darkGray|lightGray)\b"#),
        Rule(name: "Color(red:/white:/hue:)", pattern: #"\bColor\(\s*(red|white|hue)\s*:"#),
        Rule(name: "Color(.sRGB…)", pattern: #"\bColor\(\s*\.(sRGB|sRGBLinear|displayP3)\b"#),
        Rule(name: "NSColor component initialiser",
             pattern: #"\bNSColor\(\s*(red|srgbRed|calibratedRed|calibratedWhite|calibratedHue|deviceRed|deviceWhite|deviceHue|deviceCyan|white|hue|displayP3Red|genericGamma22White|colorSpace)\s*:"#),
        Rule(name: "CGColor(…)", pattern: #"\bCGColor\("#),
        Rule(name: "#colorLiteral", pattern: #"#colorLiteral"#),
    ]

    /// The one place a component initialiser is the point: `PaletteColor`
    /// builds its light and dark values from `0xRRGGBB` (#0639).
    static let exemptions: [(file: String, rule: String)] = [
        ("BranchColors.swift", "NSColor component initialiser"),
    ]

    /// Every forbidden spelling in `source`, as `file:line: rule — text`.
    static func hits(in source: String, fileName: String) -> [String] {
        var found: [String] = []
        for (index, rawLine) in source.components(separatedBy: "\n").enumerated() {
            let code = rawLine.range(of: "//").map { String(rawLine[..<$0.lowerBound]) } ?? rawLine
            for rule in rules where !exemptions.contains(where: { $0.file == fileName && $0.rule == rule.name }) {
                if code.range(of: rule.pattern, options: .regularExpression) != nil {
                    found.append("\(fileName):\(index + 1): \(rule.name) — \(rawLine.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        return found
    }

    static var yardUISources: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // YardUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // YardKit (package root)
            .appendingPathComponent("Sources", isDirectory: true)
            .appendingPathComponent("YardUI", isDirectory: true)
    }

    @Test func noYardUISourceSpellsANonAdaptiveColour() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: Self.yardUISources.path)
            .filter { $0.hasSuffix(".swift") }
            .sorted()
        // The directory read must have found the views, or an empty scan passes.
        #expect(files.count > 50, "read only \(files.count) files from \(Self.yardUISources.path)")
        #expect(files.contains("BranchMapView.swift"))
        var hits: [String] = []
        for file in files {
            let source = try String(contentsOf: Self.yardUISources.appendingPathComponent(file), encoding: .utf8)
            hits += Self.hits(in: source, fileName: file)
        }
        #expect(hits.isEmpty, "non-adaptive colours:\n\(hits.joined(separator: "\n"))")
    }

    @Test(arguments: [
        "x.fill(Color.black)",
        ".foregroundStyle(.white)",
        ".shadow(color: .black.opacity(0.18), radius: 6)",
        "Color(red: 0.2, green: 0.3, blue: 0.4)",
        "Color(white: 0.5)",
        "Color(hue: 0.5, saturation: 1, brightness: 1)",
        "Color(.sRGB, red: 1, green: 0, blue: 0)",
        "NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)",
        "NSColor(calibratedWhite: 0.2, alpha: 1)",
        "Color(nsColor: .darkGray)",
        "CGColor(gray: 0, alpha: 1)",
        "#colorLiteral(red: 1, green: 0, blue: 0, alpha: 1)",
    ])
    func aPlantedNonAdaptiveColourIsCaught(line: String) {
        #expect(Self.hits(in: "let v = \(line)", fileName: "Planted.swift").count == 1)
    }

    @Test(arguments: [
        "Color.accentColor.opacity(0.25)",
        "Color.secondary.opacity(0.08)",
        ".foregroundStyle(.orange)",
        "result[lane] = .gray",
        "Color(nsColor: .separatorColor)",
        "Color(nsColor: .shadowColor).opacity(0.18)",
        ".background(.background, in: RoundedRectangle(cornerRadius: 8))",
        "clearing.fill(dot, with: .foreground)",
        "text.trimmingCharacters(in: .whitespacesAndNewlines)",
        "PaletteColor(light: 0xC25E00, dark: 0xFF9230).color",
        "x = 1 // no Color(red:...) or .black appears anywhere",
    ])
    func anAdaptiveColourPasses(line: String) {
        #expect(Self.hits(in: "let v = \(line)", fileName: "Planted.swift").isEmpty)
    }

    @Test func onlyThePaletteMayBuildAColourFromComponents() {
        let line = "NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)"
        #expect(Self.hits(in: line, fileName: "BranchColors.swift").isEmpty)
        #expect(Self.hits(in: line, fileName: "FileDiffView.swift").count == 1)
        // The exemption is for that rule only: a `.black` there still hits.
        #expect(Self.hits(in: "x.fill(Color.black)", fileName: "BranchColors.swift").count == 1)
    }
}
