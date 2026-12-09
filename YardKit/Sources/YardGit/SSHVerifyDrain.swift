// SSHVerifyDrain.swift — keeps `git log %G?` alive when the SSH verifier skips its stdin (#0726)

import Foundation

/// Works around a race in git's SSH signature verification (#0726).
///
/// For `%G?` on an SSH-signed commit git runs `<gpg.ssh.program> -Y
/// check-novalidate` (or `-Y verify`) and writes the signed payload to its
/// stdin. When the program rejects the signature blob without reading stdin
/// -- ssh-keygen does this for a blob it cannot parse -- and exits before
/// git's write lands, git takes `SIGPIPE` and dies (`terminationStatus` 13),
/// failing the whole `git log`. git guards the same pipe for `gpg.program`
/// but not for the SSH path. Measured on git 2.54.0: 12 of 1600 runs died
/// under parallel load with a ~200-byte payload, and 10 of 10 with no load
/// once the payload exceeds the 64 KB pipe buffer.
///
/// The fix points `gpg.ssh.program` at a shim for the reads that ask for
/// `%G?`. The shim runs the user's real program, then drains whatever stdin
/// it left unread, so git's write always has a reader. Verification results
/// do not change.
enum SSHVerifyDrain {

    /// Environment variable carrying the real program to the shim.
    static let programVariable = "SWITCHYARD_GPG_SSH_PROGRAM"

    /// Only the stdin-bearing operations drain: git gives `find-principals`
    /// no stdin of its own, and draining an inherited stdin could block.
    static let script = """
    #!/bin/sh
    # Installed by Switchyard (#0726). Runs the configured gpg.ssh.program, then
    # drains the signed payload it left unread so git never dies of SIGPIPE.
    "${\(programVariable):-ssh-keygen}" "$@"
    status=$?
    case "$1 $2" in
    "-Y check-novalidate" | "-Y verify") cat >/dev/null ;;
    esac
    exit "$status"

    """

    static let shimName = "switchyard-gpg-ssh-drain-1.sh"

    /// The arguments to put ahead of the git subcommand, and the environment
    /// to merge, for one `%G?` read. Empty when the shim cannot be installed,
    /// which leaves the call exactly as it was before #0726.
    struct Invocation: Equatable, Sendable {
        let arguments: [String]
        let environment: [String: String]
    }

    static func invocation(
        configuredProgram: String?,
        directory: URL = FileManager.default.temporaryDirectory
    ) -> Invocation {
        guard let shim = installedShim(in: directory) else {
            return Invocation(arguments: [], environment: [:])
        }
        var environment: [String: String] = [:]
        if let configuredProgram, !configuredProgram.isEmpty {
            environment[programVariable] = configuredProgram
        }
        return Invocation(arguments: ["-c", "gpg.ssh.program=\(shim)"], environment: environment)
    }

    /// The repository's effective `gpg.ssh.program`, or `nil` when unset.
    static func configuredProgram(
        in workingDirectory: String,
        git: GitProcess,
        extraEnvironment: [String: String]
    ) -> String? {
        let output = try? git.capture(
            ["config", "--get", "gpg.ssh.program"],
            workingDirectory: workingDirectory,
            extraEnvironment: extraEnvironment
        )
        return program(from: output)
    }

    /// Async twin of `configuredProgram(in:git:extraEnvironment:)`.
    static func configuredProgram(
        in workingDirectory: String,
        git: GitProcess,
        extraEnvironment: [String: String]
    ) async -> String? {
        let output = try? await git.capture(
            ["config", "--get", "gpg.ssh.program"],
            workingDirectory: workingDirectory,
            extraEnvironment: extraEnvironment
        )
        return program(from: output)
    }

    private static func program(from output: GitProcess.Output?) -> String? {
        guard let output, output.exitCode == 0 else { return nil }
        let value = output.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// Path of the shim in `directory`, writing it first when it is missing,
    /// not executable, or holds different content. Written to a unique name
    /// and `rename(2)`d into place, so concurrent callers never see a partial
    /// file. `nil` when it cannot be written.
    static func installedShim(in directory: URL) -> String? {
        let target = directory.appendingPathComponent(shimName)
        let expected = Data(script.utf8)
        let fileManager = FileManager.default
        if fileManager.isExecutableFile(atPath: target.path),
           (try? Data(contentsOf: target)) == expected {
            return target.path
        }
        let staging = directory.appendingPathComponent("\(shimName).\(UUID().uuidString)")
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try expected.write(to: staging)
            try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: staging.path)
            guard rename(staging.path, target.path) == 0 else {
                try? fileManager.removeItem(at: staging)
                return nil
            }
            return target.path
        } catch {
            try? fileManager.removeItem(at: staging)
            return nil
        }
    }
}
