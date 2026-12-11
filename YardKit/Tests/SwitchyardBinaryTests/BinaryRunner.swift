// BinaryRunner.swift — runs a built executable as a subprocess (#0729).

import Foundation
import Testing
@testable import YardKit

/// What a caller sees from one invocation of a built binary.
struct BinaryResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String

    /// stdout as exactly one JSON envelope: the whole of stdout parses as one
    /// JSON object, it is one line (envelopes are compact), and it carries
    /// `schemaVersion: 1`. Two envelopes on stdout (#0714) fail the parse.
    func oneEnvelope(sourceLocation: SourceLocation = #_sourceLocation) throws -> [String: Any] {
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(!trimmed.contains("\n"), "stdout is more than one line: \(stdout)", sourceLocation: sourceLocation)
        let object = try JSONSerialization.jsonObject(with: Data(trimmed.utf8))
        let envelope = try #require(object as? [String: Any], "stdout is not a JSON object: \(stdout)",
                                    sourceLocation: sourceLocation)
        #expect(envelope["schemaVersion"] as? Int == 1, "no schemaVersion 1 in \(stdout)", sourceLocation: sourceLocation)
        return envelope
    }

    /// `error.code` of a failure envelope, after checking `ok == false`.
    func failureCode(sourceLocation: SourceLocation = #_sourceLocation) throws -> String? {
        let envelope = try oneEnvelope(sourceLocation: sourceLocation)
        #expect(envelope["ok"] as? Bool == false, "expected ok=false: \(stdout)", sourceLocation: sourceLocation)
        return (envelope["error"] as? [String: Any])?["code"] as? String
    }
}

/// Locates and runs the executables `swift build` put next to the test bundle.
enum BinaryRunner {
    private final class BundleAnchor {}

    /// `.build/<config>` — the test bundle `YardKitPackageTests.xctest` lives
    /// there beside every executable product.
    static var productsDirectory: URL {
        Bundle(for: BundleAnchor.self).bundleURL.deletingLastPathComponent()
    }

    static var switchyard: URL { productsDirectory.appendingPathComponent("switchyard") }
    static var yardEngine: URL { productsDirectory.appendingPathComponent("yard-engine") }

    /// A Mach service name no launchd job can hold. Must not contain the
    /// bundle identifier (`ServiceNamesTests.noOtherSwiftSourceHardcodesTheIdentifiers`).
    static let unreachableBroker = "invalid.switchyard-binary-tests.\(UUID().uuidString)"

    /// Runs `executable` with `arguments` in `directory`. The environment is
    /// minimal and always carries the broker override, so nothing this
    /// suite runs can reach — or launch — the real app. stdout and stderr go
    /// to files rather than pipes: `schema` prints thousands of lines, enough
    /// to fill a pipe nobody reads until the child exits.
    ///
    /// `json` (#0743): plain text is the default output, so a test of the
    /// JSON contract gets a global `--json` prepended unless its argv already
    /// carries one. Pass `json: false` to see exactly what a person sees.
    static func run(
        _ executable: URL,
        _ arguments: [String],
        in directory: URL,
        json: Bool = true
    ) async throws -> BinaryResult {
        let arguments = json && !arguments.contains("--json") ? ["--json"] + arguments : arguments
        #expect(FileManager.default.isExecutableFile(atPath: executable.path),
                "\(executable.path) is missing; scripts/test.sh runs `swift build` first")
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("yard-binary-run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let outURL = scratch.appendingPathComponent("stdout")
        let errURL = scratch.appendingPathComponent("stderr")
        FileManager.default.createFile(atPath: outURL.path, contents: nil)
        FileManager.default.createFile(atPath: errURL.path, contents: nil)
        let out = try FileHandle(forWritingTo: outURL)
        let err = try FileHandle(forWritingTo: errURL)

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let inherited = ProcessInfo.processInfo.environment
        process.environment = [
            "PATH": inherited["PATH"] ?? "/usr/bin:/bin",
            "HOME": inherited["HOME"] ?? NSHomeDirectory(),
            "XDG_STATE_HOME": scratch.appendingPathComponent("state").path,
            ServiceNames.brokerServiceOverrideVariable: unreachableBroker,
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = out
        process.standardError = err

        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { @Sendable finished in
                continuation.resume(returning: finished.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        try out.close()
        try err.close()
        return BinaryResult(
            exitCode: status,
            stdout: try String(contentsOf: outURL, encoding: .utf8),
            stderr: try String(contentsOf: errURL, encoding: .utf8))
    }

    /// A plain directory that is not inside any git repository.
    static func makePlainDirectory() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("yard-plain-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
