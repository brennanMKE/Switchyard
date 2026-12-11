// PlainTextBinaryTests.swift — plain text by default, JSON with --json (#0743).

import Foundation
import Testing
@testable import YardKit

@Suite("switchyard plain-text default")
struct PlainTextBinaryTests {

    @Test("without --json a local command prints plain text, not JSON", arguments: Place.allCases)
    func localCommandIsPlain(place: Place) async throws {
        // Bare `switchyard` answers locally with a version-summary envelope.
        let result = try await withDirectory(place) {
            try await BinaryRunner.run(BinaryRunner.switchyard, [], in: $0, json: false)
        }
        #expect(result.exitCode == 0)
        #expect(result.stdout.hasPrefix("switchyard "), "stdout: \(result.stdout)")
        #expect(!result.stdout.contains("schemaVersion"), "JSON on stdout: \(result.stdout)")
        #expect((try? JSONSerialization.jsonObject(with: Data(result.stdout.utf8))) == nil)
        #expect(result.stdout.hasSuffix("\n"))
    }

    @Test("without --json an error is `error:` on stderr, nothing on stdout, exit unchanged",
          arguments: Place.allCases)
    func errorIsPlain(place: Place) async throws {
        let result = try await withDirectory(place) {
            try await BinaryRunner.run(BinaryRunner.switchyard, ["bogus"], in: $0, json: false)
        }
        #expect(result.exitCode == 1)
        #expect(result.stdout.isEmpty, "stdout: \(result.stdout)")
        #expect(result.stderr == "error: Unknown subcommand 'bogus'.\n", "stderr: \(result.stderr)")
    }

    @Test("without --json an app-backed failure prints its hint on stderr, exit 2")
    func remoteErrorHasHint() async throws {
        let result = try await withDirectory(.repository) {
            try await BinaryRunner.run(BinaryRunner.switchyard, ["whereami"], in: $0, json: false)
        }
        #expect(result.exitCode == 2)
        #expect(result.stdout.isEmpty, "stdout: \(result.stdout)")
        let lines = result.stderr.split(separator: "\n")
        #expect(lines.count == 2, "stderr: \(result.stderr)")
        #expect(lines.first?.hasPrefix("error: ") == true)
        #expect(lines.last?.hasPrefix("hint: ") == true)
    }

    @Test("with --json the output is one envelope ending in a newline",
          arguments: [["noop", "--json"], ["--json", "bogus"]])
    func jsonIsOneEnvelope(argv: [String]) async throws {
        let result = try await withDirectory(.plainDirectory) {
            try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0, json: false)
        }
        #expect(try result.oneEnvelope()["schemaVersion"] as? Int == 1)
        #expect(result.stdout.hasSuffix("}\n"), "stdout: \(result.stdout)")
    }

    @Test("yard-engine prints plain text without --json and one envelope with it")
    func yardEngine() async throws {
        let plain = try await withDirectory(.repository) {
            try await BinaryRunner.run(BinaryRunner.yardEngine, ["whereami"], in: $0, json: false)
        }
        #expect(plain.exitCode == 0, "\(plain.stderr)")
        #expect(plain.stdout.hasPrefix("On branch "), "stdout: \(plain.stdout)")
        let json = try await withDirectory(.repository) {
            try await BinaryRunner.run(BinaryRunner.yardEngine, ["whereami"], in: $0)
        }
        #expect(try json.oneEnvelope()["ok"] as? Bool == true)
    }

    @Test("schema stays JSON without --json")
    func schemaStaysJSON() async throws {
        let result = try await withDirectory(.plainDirectory) {
            try await BinaryRunner.run(BinaryRunner.switchyard, ["schema"], in: $0, json: false)
        }
        #expect((try? JSONSerialization.jsonObject(with: Data(result.stdout.utf8))) != nil)
    }
}
