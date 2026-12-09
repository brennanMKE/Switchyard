// SwitchyardBinaryTests.swift — the real `switchyard`, as a subprocess (#0729).
//
// Everything here is answered without the app. A command that does reach
// the app path meets `SWITCHYARD_BROKER_SERVICE_NAME` (set by BinaryRunner)
// and exits 2 instead of reaching or launching Switchyard.app — so a
// routing regression shows up as a wrong exit code, never as a launched app.

import Foundation
import Testing
import YardGit
@testable import YardKit

/// Where an invocation runs: inside a fixture repository, or in a plain
/// directory outside any repository. The CLI's local answers must not
/// depend on which.
enum Place: String, CaseIterable, CustomTestStringConvertible {
    case repository, plainDirectory
    var testDescription: String { rawValue }
}

/// Runs `body` with a directory of the given kind, cleaned up afterwards.
func withDirectory<T>(_ place: Place, _ body: (URL) async throws -> T) async throws -> T {
    switch place {
    case .repository:
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        return try await body(repo.url)
    case .plainDirectory:
        let dir = try BinaryRunner.makePlainDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        return try await body(dir)
    }
}

/// Every invocable command name in the registry, split into argv words
/// (`wt where` → `["wt", "where"]`).
let registryCommands: [[String]] = CommandRegistry.all
    .filter { $0.name != CommandRegistry.switchyardSpec.name }
    .map { $0.name.split(separator: " ").map(String.init) }

@Suite("switchyard binary")
struct SwitchyardBinaryTests {

    // MARK: - Top-level help (#0706, #0707)

    @Test("top-level help forms print the command list and exit 0",
          arguments: Place.allCases, [["--help"], ["-h"], ["--json", "-h"], ["-h", "--json"]])
    func topLevelHelp(place: Place, argv: [String]) async throws {
        let result = try await withDirectory(place) { try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0) }
        #expect(result.exitCode == 0, "\(argv): \(result.stderr)")
        #expect(result.stderr.isEmpty)
        #expect(result.stdout.hasPrefix("switchyard — "))
        #expect(result.stdout.contains("\nCommands:\n"), "#0707: --help must list subcommands")
        for command in ["whereami", "status", "wt where", "commit", "skill"] {
            #expect(result.stdout.contains("\n    \(command)\t"), "help lists no '\(command)'")
        }
    }

    // MARK: - Per-command help (#0708)

    @Test("every command's --help and -h is answered locally, exit 0, without the app",
          arguments: ["--help", "-h"])
    func everyCommandHelp(flag: String) async throws {
        #expect(registryCommands.count > 40, "the registry shrank: \(registryCommands.count)")
        try await withDirectory(.plainDirectory) { dir in
            for words in registryCommands {
                let result = try await BinaryRunner.run(BinaryRunner.switchyard, words + [flag], in: dir)
                let name = words.joined(separator: " ")
                #expect(result.exitCode == 0, "\(name) \(flag) exited \(result.exitCode): \(result.stdout)\(result.stderr)")
                #expect(result.stdout.hasPrefix("\(name) — "), "\(name) \(flag) printed: \(result.stdout.prefix(120))")
                #expect(result.stderr.isEmpty, "\(name) \(flag) stderr: \(result.stderr)")
            }
        }
    }

    @Test("help after other arguments is still help, and --json does not change it",
          arguments: [
            (["commit", "--message", "x", "--help"], "commit"),
            (["status", "--json", "-h"], "status"),
            (["wt", "where", "-h"], "wt where"),
          ])
    func helpAmongArguments(argv: [String], name: String) async throws {
        let result = try await withDirectory(.repository) { try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0) }
        #expect(result.exitCode == 0, "\(argv): \(result.stdout)\(result.stderr)")
        #expect(result.stdout.hasPrefix("\(name) — "), "\(argv) printed: \(result.stdout.prefix(120))")
    }

    @Test("a --help that is a flag's value is not a help request: commit --message --help reaches the app path")
    func helpAsFlagValue() async throws {
        let result = try await withDirectory(.repository) {
            try await BinaryRunner.run(BinaryRunner.switchyard, ["commit", "--message", "--help"], in: $0)
        }
        #expect(result.exitCode == 2, "\(result.stdout)")
        #expect(try result.failureCode() == "broker_unreachable")
    }

    // MARK: - Version

    @Test("version forms print one line and exit 0", arguments: [["--version"], ["-v"]])
    func version(argv: [String]) async throws {
        let result = try await withDirectory(.plainDirectory) { try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0) }
        #expect(result.exitCode == 0)
        #expect(result.stdout.hasPrefix("switchyard "))
        #expect(result.stdout.trimmingCharacters(in: .newlines).split(separator: "\n").count == 1)
    }

    // MARK: - Usage errors (exit 1, one envelope)

    @Test("an unknown command is a usage error answered locally: exit 1, one envelope",
          arguments: Place.allCases,
          [["bogus"], ["wehreami"], ["bogus", "--json"], ["--agent"]])
    func usageErrors(place: Place, argv: [String]) async throws {
        let result = try await withDirectory(place) { try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0) }
        #expect(result.exitCode == 1, "\(argv): \(result.stdout)")
        #expect(try result.failureCode() == "usage")
        #expect(result.stderr.hasPrefix("[error] usage: "), "stderr: \(result.stderr)")
    }

    // MARK: - Local JSON commands

    @Test("noop prints one success envelope", arguments: Place.allCases)
    func noop(place: Place) async throws {
        let result = try await withDirectory(place) { try await BinaryRunner.run(BinaryRunner.switchyard, ["noop", "--json"], in: $0) }
        #expect(result.exitCode == 0)
        #expect(try result.oneEnvelope()["ok"] as? Bool == true)
        #expect(result.stderr.isEmpty)
    }

    @Test("schema prints one JSON document naming every registry command")
    func schema() async throws {
        let result = try await withDirectory(.plainDirectory) { try await BinaryRunner.run(BinaryRunner.switchyard, ["schema"], in: $0) }
        #expect(result.exitCode == 0)
        // Pretty-printed, so one JSON value rather than one line.
        let object = try JSONSerialization.jsonObject(with: Data(result.stdout.utf8))
        let envelope = try #require(object as? [String: Any])
        #expect(envelope["schemaVersion"] as? Int == 1)
        #expect(envelope["ok"] as? Bool == true)
        let commands = try #require((envelope["result"] as? [String: Any])?["commands"] as? [[String: Any]])
        #expect(commands.count == CommandRegistry.all.count)
    }

    @Test("skill prints the agent skill as text, exit 0, with no app and no repository")
    func skill() async throws {
        let result = try await withDirectory(.plainDirectory) { try await BinaryRunner.run(BinaryRunner.switchyard, ["skill"], in: $0) }
        #expect(result.exitCode == 0, "\(result.stderr)")
        #expect(result.stdout.hasPrefix("---\n"), "skill output starts: \(result.stdout.prefix(80))")
    }

    // MARK: - App-backed commands without the app (#0722)

    @Test("an app-backed command with no reachable broker exits 2, one envelope with a hint",
          arguments: Place.allCases, [["whereami"], ["status", "--json"], ["wt"], ["log", "-n", "1"]])
    func appBackedWithoutBroker(place: Place, argv: [String]) async throws {
        let result = try await withDirectory(place) { try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0) }
        #expect(result.exitCode == 2, "\(argv): \(result.stdout)")
        let envelope = try result.oneEnvelope()
        #expect(envelope["ok"] as? Bool == false)
        let error = try #require(envelope["error"] as? [String: Any])
        #expect(error["code"] as? String == "broker_unreachable")
        #expect((error["hint"] as? String)?.isEmpty == false, "#0722: no hint in \(result.stdout)")
        #expect(result.stderr.hasPrefix("[error] broker_unreachable: "))
    }
}
