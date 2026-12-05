// VerifyRevisionRequiredTests.swift — verify's documentation matches its parser (#0723)

import Foundation
import Testing
import YardKit
@testable import YardCommands

/// `verify` requires its revision (#0348: "never a default guess"), so its
/// summary — which `--help`, `schema` and the generated skill all render —
/// must not promise a default the parser refuses.
@Suite("#0723: verify's revision is required, and documented so")
struct VerifyRevisionRequiredTests {

    @Test func theSummaryClaimsNoDefaultRevision() throws {
        let spec = try #require(CommandRegistry.lookup(name: "verify"))
        #expect(!spec.summary.contains("default"), "summary: \(spec.summary)")
        #expect(spec.usage == "verify <revision>")
    }

    /// The other half of the agreement: omitting the revision is a usage
    /// refusal, exit 1, outside a repository as inside one.
    @Test func omittingTheRevisionIsAUsageRefusal() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("yard-verify-required-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let result = try #require(runEngineCommand(arguments: ["verify"], workingDirectory: directory.path))
        #expect(result.exitCode == .usage)
        #expect(result.stdout.contains(#""code":"usage""#), "stdout: \(result.stdout)")
    }

    /// The generated skill renders the registry's summary: the regenerated
    /// file must not carry the old "(default HEAD)" either.
    @Test func theCheckedInSkillClaimsNoDefaultForVerify() throws {
        let skill = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // YardCommandsTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // YardKit
            .deletingLastPathComponent()   // repository root
            .appendingPathComponent("skills/switchyard/SKILL.md")
        let text = try String(contentsOf: skill, encoding: .utf8)
        let spec = try #require(CommandRegistry.lookup(name: "verify"))
        #expect(text.contains(spec.summary))
        #expect(!text.contains("one commit (default HEAD)"))
    }
}
