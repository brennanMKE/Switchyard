// OpenBinaryTests.swift — `switchyard open` and `switchyard <dir>` as a subprocess (#0741).
//
// BinaryRunner sets SWITCHYARD_BROKER_SERVICE_NAME, so an `open` that gets
// as far as the app exits 2 broker_unreachable instead of reaching or
// launching Switchyard.app.

import Foundation
import Testing
import YardGit
@testable import YardKit

@Suite("switchyard open binary")
struct OpenBinaryTests {

    @Test("outside a repository, open is exit 6: one envelope with a hint, ending in a newline",
          arguments: [["."], ["open"], ["open", "."], [".", "--json"]])
    func notARepository(argv: [String]) async throws {
        let result = try await withDirectory(.plainDirectory) { try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0) }
        #expect(result.exitCode == 6, "\(argv): \(result.stdout)")
        #expect(try result.failureCode() == "repository_error")
        let error = try #require(try result.oneEnvelope()["error"] as? [String: Any])
        #expect((error["hint"] as? String)?.isEmpty == false)
        #expect(result.stdout.hasSuffix("}\n"), "no trailing newline: \(result.stdout.debugDescription)")
        #expect(result.stderr.hasPrefix("[error] repository_error: "))
    }

    @Test("inside a repository, open and <dir> reach the app (exit 2 with no broker)",
          arguments: [["."], ["open"], ["open", "."], ["./"]])
    func repositoryReachesTheApp(argv: [String]) async throws {
        let result = try await withDirectory(.repository) { try await BinaryRunner.run(BinaryRunner.switchyard, argv, in: $0) }
        #expect(result.exitCode == 2, "\(argv): \(result.stdout)")
        #expect(try result.failureCode() == "broker_unreachable")
        #expect(result.stdout.hasSuffix("}\n"))
    }

    @Test("an absolute repository path opens from anywhere")
    func absolutePathFromElsewhere() async throws {
        let repo = try FixtureRepository.linear()
        defer { repo.destroy() }
        let result = try await withDirectory(.plainDirectory) {
            try await BinaryRunner.run(BinaryRunner.switchyard, [repo.url.path], in: $0)
        }
        #expect(result.exitCode == 2, "\(result.stdout)")
        #expect(try result.failureCode() == "broker_unreachable")
    }

    @Test("a word that is not a directory stays a usage error naming it", arguments: Place.allCases)
    func notADirectory(place: Place) async throws {
        let result = try await withDirectory(place) { try await BinaryRunner.run(BinaryRunner.switchyard, ["notadir"], in: $0) }
        #expect(result.exitCode == 1)
        #expect(try result.failureCode() == "usage")
        #expect(result.stdout.contains("Unknown subcommand 'notadir'."))
        #expect(result.stdout.hasSuffix("}\n"))
    }

    @Test("a subcommand wins over a directory of the same name")
    func subcommandWins() async throws {
        let result = try await withDirectory(.plainDirectory) { dir in
            try FileManager.default.createDirectory(
                at: dir.appendingPathComponent("status"), withIntermediateDirectories: true)
            return try await BinaryRunner.run(BinaryRunner.switchyard, ["status"], in: dir)
        }
        // `status` went to the app (2); `open status` would have been 6.
        #expect(result.exitCode == 2, "\(result.stdout)")
        #expect(try result.failureCode() == "broker_unreachable")
    }

    @Test("open --help prints its help, and the top-level help lists it")
    func help() async throws {
        let own = try await withDirectory(.plainDirectory) { try await BinaryRunner.run(BinaryRunner.switchyard, ["open", "--help"], in: $0) }
        #expect(own.exitCode == 0)
        #expect(own.stdout.hasPrefix("open — "), "\(own.stdout.prefix(80))")
        let top = try await withDirectory(.plainDirectory) { try await BinaryRunner.run(BinaryRunner.switchyard, ["--help"], in: $0) }
        #expect(top.stdout.contains("\n    open\t"))
    }
}
