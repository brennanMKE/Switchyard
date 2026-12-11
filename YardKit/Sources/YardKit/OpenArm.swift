// OpenArm.swift — `switchyard open [path]` and the `switchyard <dir>` shorthand (#0741)

import AppKit
import Foundation

/// `switchyard open [path]` (default `.`): opens the repository at `path` in
/// the app, or focuses the window already showing it, and brings the app to
/// the front — the terminal's `code .`. `switchyard <dir>` is the same
/// command when `<dir>` is an existing directory and not a subcommand name
/// (`shorthand(_:workingDirectory:)`).
///
/// **Checked here before the app is reached.** The path must be an existing
/// directory inside a git repository, or the arm exits 6 `repository_error`
/// without connecting — so `switchyard .` in a plain folder neither launches
/// the app nor opens a window, the same reason an unknown subcommand is
/// answered locally (`Route.unknown`). The check asks git
/// (`git rev-parse --git-dir`), never the filesystem for a `.git`. The app
/// then resolves the repository again through `WorktreeContext`
/// (`ServedRepositoryOpen` in YardUI), which decides the reported `path`.
///
/// **Activation.** Unlike the background window #0730 shows for an agent's
/// writing command, `open` is an explicit request to see the repository: on
/// success the CLI activates the running app through Launch Services, as
/// `open -a` does. The app's own `NSApp.activate()` is only a request under
/// macOS 14's cooperative activation and is refused while the terminal is
/// frontmost (measured by #0730's spike).
public enum OpenArm {

    /// The subcommand name, as registered in `CommandRegistry.all`.
    static let commandName = "open"

    /// `switchyard <dir>` → `open <dir>`: exactly one argument, not a flag,
    /// not a command this build knows (a subcommand named like a directory
    /// in the working directory always wins), and an existing directory.
    /// Anything else is returned unchanged, so a word that is not a directory
    /// stays the unknown-subcommand usage error.
    static func shorthand(_ arguments: [String], workingDirectory: String) -> [String] {
        guard arguments.count == 1, let word = arguments.first,
              !word.isEmpty, !word.hasPrefix("-"),
              route(arguments) == .unknown,
              isDirectory(absolutePath(word, relativeTo: workingDirectory))
        else { return arguments }
        return [commandName, word]
    }

    /// `path` made absolute against `workingDirectory` and standardized
    /// (`.` and `..` removed). A leading `~` the shell did not expand (a
    /// quoted argument) is expanded here.
    static func absolutePath(_ path: String, relativeTo workingDirectory: String) -> String {
        let expanded = (path as NSString).expandingTildeInPath
        let url = expanded.hasPrefix("/")
            ? URL(fileURLWithPath: expanded)
            : URL(fileURLWithPath: workingDirectory).appendingPathComponent(expanded)
        return url.standardizedFileURL.path
    }

    static func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// Parses `open [path]`: no flags (help was answered before dispatch), at
    /// most one path. Returns the path argument, `.` when omitted.
    static func parse(_ arguments: [String]) -> Result<String, CLIUsageRefusal> {
        let tail = Array(arguments.dropFirst())
        if let flag = tail.first(where: { $0.hasPrefix("-") && $0 != "-" }) {
            return .failure(CLIUsageRefusal(message: "open takes no flags; got '\(flag)'."))
        }
        guard tail.count <= 1 else {
            return .failure(CLIUsageRefusal(
                message: "open takes at most one path; got \(tail.count) arguments."))
        }
        return .success(tail.first ?? ".")
    }

    struct CLIUsageRefusal: Error, Equatable {
        let message: String
    }

    /// True when `directory` is inside a git repository, asking
    /// `git rev-parse --git-dir` there. `GIT_DIR` and `GIT_WORK_TREE` are
    /// removed from the child's environment so a caller's (a hook's) cannot
    /// make every directory look like a repository.
    static func isInsideRepository(_ directory: String) async -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["rev-parse", "--git-dir"]
        process.currentDirectoryURL = URL(fileURLWithPath: directory)
        var environment = ProcessInfo.processInfo.environment
        for name in ["GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE"] {
            environment.removeValue(forKey: name)
        }
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return await withCheckedContinuation { continuation in
            process.terminationHandler = { @Sendable finished in
                continuation.resume(returning: finished.terminationStatus == 0)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: false)
            }
        }
    }

    /// Brings the running app to the front through Launch Services, as
    /// `open -a` does. Never under the broker override (#0729): that names a
    /// broker the real app does not serve, so there is no app to activate.
    static func activateRunningApp() async {
        guard ProcessInfo.processInfo.environment[ServiceNames.brokerServiceOverrideVariable]?.isEmpty ?? true,
              let url = NSRunningApplication
                .runningApplications(withBundleIdentifier: ServiceNames.bundleIdentifier)
                .first?.bundleURL
        else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.addsToRecentItems = false
        _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    /// Runs `open [path]`. `isRepository` and `activate` are injectable so
    /// the arm is testable without git or a running app.
    static func run(
        arguments: [String],
        workingDirectory: String,
        connect: () async throws -> AppConnection,
        isRepository: (String) async -> Bool = { await isInsideRepository($0) },
        activate: () async -> Void = { await activateRunningApp() },
        performTimeout: Duration = AppConnection.performReplyCeiling
    ) async -> (stdout: String, stderr: String, exitCode: ExitCode) {
        let argument: String
        switch parse(arguments) {
        case let .failure(refusal):
            return failure(.usage, refusal.message)
        case let .success(value):
            argument = value
        }
        let path = absolutePath(argument, relativeTo: workingDirectory)
        guard isDirectory(path) else {
            return failure(.repositoryError, "No such directory: \(path).",
                           hint: "Pass the path of a git working tree: switchyard open ~/src/project.")
        }
        guard await isRepository(path) else {
            return failure(.repositoryError, "Not a git repository: \(path).",
                           hint: "Run switchyard open inside a git working tree, or pass the path of one; git init makes one.")
        }
        do {
            let app = try await connect()
            defer { app.close() }
            let (data, code) = try await app.perform(
                arguments: [commandName, path], workingDirectory: path, timeout: performTimeout)
            let exitCode = ExitCode(fromAppReply: code)
            if exitCode == .success {
                await activate()
            }
            return (stdout: String(decoding: data, as: UTF8.self), stderr: "", exitCode: exitCode)
        } catch let error as AppConnectionError {
            return failure(error.exitCode, String(describing: error))
        } catch let error as CLIError {
            return failure(error.exitCode, String(describing: error), hint: error.hint)
        } catch {
            return failure(.requestFailed, String(describing: error))
        }
    }

    private static func failure(
        _ exitCode: ExitCode, _ message: String, hint: String? = nil
    ) -> (stdout: String, stderr: String, exitCode: ExitCode) {
        let code = EnvelopeErrorCode(rawValue: exitCode.codeLabel) ?? .requestFailed
        let env = EnvelopeFail(code: code, message: message, hint: hint)
        var human = "[error] \(env.error.code.rawValue): \(env.error.message)\n"
        if let hint { human += "[hint] \(hint)\n" }
        return (stdout: jsonString(env), stderr: human, exitCode: exitCode)
    }
}
