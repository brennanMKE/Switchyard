// OpenArmTests.swift — `switchyard open [path]` and `switchyard <dir>` (#0741)

import Foundation
import Testing
@testable import YardKit

/// A temporary directory, removed by `cleanUp()`. `git` makes it a
/// repository with `/usr/bin/git init` (no commits needed: `rev-parse
/// --git-dir` answers in an empty repository).
private struct Scratch {
    let url: URL

    init(git: Bool) throws {
        url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("yard-open-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        if git {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = ["init", "--quiet", url.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            #expect(process.terminationStatus == 0, "git init failed")
        }
    }

    var path: String { url.path }

    func makeDirectory(_ name: String) throws {
        try FileManager.default.createDirectory(
            at: url.appendingPathComponent(name), withIntermediateDirectories: true)
    }

    func cleanUp() { try? FileManager.default.removeItem(at: url) }
}

@Suite("open: routing, path resolution, not-a-repository")
struct OpenArmTests {

    // MARK: - `switchyard <dir>` routing

    @Test func anExistingDirectoryIsOpen() throws {
        let scratch = try Scratch(git: false)
        defer { scratch.cleanUp() }
        try scratch.makeDirectory("sub")
        for word in [".", "..", "./sub", "sub", scratch.path, scratch.path + "/sub/"] {
            #expect(OpenArm.shorthand([word], workingDirectory: scratch.path) == ["open", word], "\(word)")
        }
    }

    @Test func aWordThatIsNotADirectoryIsLeftAlone() throws {
        let scratch = try Scratch(git: false)
        defer { scratch.cleanUp() }
        FileManager.default.createFile(atPath: scratch.url.appendingPathComponent("file.txt").path, contents: Data())
        for argv in [["notadir"], ["file.txt"], ["--nope"], [".", "."], []] {
            #expect(OpenArm.shorthand(argv, workingDirectory: scratch.path) == argv, "\(argv)")
        }
    }

    @Test func aSubcommandWinsOverADirectoryOfTheSameName() throws {
        let scratch = try Scratch(git: false)
        defer { scratch.cleanUp() }
        for name in ["status", "open", "noop", "skill"] {
            try scratch.makeDirectory(name)
            #expect(OpenArm.shorthand([name], workingDirectory: scratch.path) == [name], "\(name)")
        }
    }

    @Test func dispatchRunsTheSubcommandNotOpenForADirectoryNamedLikeIt() async throws {
        let scratch = try Scratch(git: false)
        defer { scratch.cleanUp() }
        try scratch.makeDirectory("status")
        var connected = false
        let result = await dispatch(arguments: ["status"], workingDirectory: scratch.path,
                                    connect: { connected = true; throw AppConnectionError.appUnavailable },
                                    environment: [:])
        // `status` reached the app; `open status` would have stopped at exit 6.
        #expect(connected)
        #expect(result.exitCode == .appUnavailable, "\(result.stdout)")
    }

    @Test func dispatchKeepsAnUnknownWordAUsageError() async {
        let result = await dispatch(arguments: ["notadir-\(UUID().uuidString)"], workingDirectory: "/",
                                    connect: { throw AppConnectionError.appUnavailable },
                                    environment: [:])
        #expect(result.exitCode == .usage)
        #expect(result.stdout.contains("Unknown subcommand"))
    }

    // MARK: - Not a repository: exit 6, never connects

    @Test(arguments: [["."], ["open"], ["open", "."], ["--json", "."]])
    func aPlainDirectoryIsARepositoryErrorWithoutConnecting(argv: [String]) async throws {
        let scratch = try Scratch(git: false)
        defer { scratch.cleanUp() }
        var connected = false
        let result = await dispatch(arguments: argv, workingDirectory: scratch.path,
                                    connect: { connected = true; throw AppConnectionError.appUnavailable },
                                    environment: [:])
        #expect(!connected, "a plain folder must not reach (or launch) the app")
        #expect(result.exitCode == .repositoryError)
        let envelope = try #require(
            try JSONSerialization.jsonObject(with: Data(result.stdout.utf8)) as? [String: Any])
        let error = try #require(envelope["error"] as? [String: Any])
        #expect(error["code"] as? String == "repository_error")
        #expect((error["message"] as? String)?.contains(scratch.path) == true)
        #expect((error["hint"] as? String)?.isEmpty == false)
        #expect(result.stderr.hasPrefix("[error] repository_error: "))
    }

    @Test func aMissingDirectoryIsARepositoryError() async {
        let result = await OpenArm.run(
            arguments: ["open", "/nonexistent-\(UUID().uuidString)"], workingDirectory: "/",
            connect: { throw AppConnectionError.appUnavailable },
            isRepository: { _ in Issue.record("checked a missing directory"); return true },
            activate: { Issue.record("activated") })
        #expect(result.exitCode == .repositoryError)
        #expect(result.stdout.contains("No such directory"))
    }

    @Test func gitDecidesWhatIsARepository() async throws {
        let repo = try Scratch(git: true)
        defer { repo.cleanUp() }
        try repo.makeDirectory("nested/deeper")
        let plain = try Scratch(git: false)
        defer { plain.cleanUp() }
        #expect(await OpenArm.isInsideRepository(repo.path))
        #expect(await OpenArm.isInsideRepository(repo.path + "/nested/deeper"))
        #expect(!(await OpenArm.isInsideRepository(plain.path)))
    }

    // MARK: - Path resolution and parsing

    @Test func pathsAreMadeAbsoluteAndStandardized() {
        #expect(OpenArm.absolutePath(".", relativeTo: "/a/b") == "/a/b")
        #expect(OpenArm.absolutePath("..", relativeTo: "/a/b") == "/a")
        #expect(OpenArm.absolutePath("./x/../y", relativeTo: "/a") == "/a/y")
        #expect(OpenArm.absolutePath("/abs/./p", relativeTo: "/a") == "/abs/p")
        #expect(OpenArm.absolutePath("~/x", relativeTo: "/a") == NSHomeDirectory() + "/x")
    }

    @Test func parseTakesAtMostOnePathAndNoFlags() throws {
        #expect(try OpenArm.parse(["open"]).get() == ".")
        #expect(try OpenArm.parse(["open", "../x"]).get() == "../x")
        #expect(throws: OpenArm.CLIUsageRefusal.self) { try OpenArm.parse(["open", "a", "b"]).get() }
        #expect(throws: OpenArm.CLIUsageRefusal.self) { try OpenArm.parse(["open", "--force"]).get() }
    }

    // MARK: - Inside a repository: the app is asked, then activated

    @Test func aRepositoryDirectoryIsSentToTheAppAbsolute() async throws {
        let repo = try Scratch(git: true)
        defer { repo.cleanUp() }
        try repo.makeDirectory("sub")
        let fake = OpenFakeApp(exitCode: 6)  // a refusal: dispatch's real activation must not run
        defer { fake.listener.invalidate() }
        let result = await dispatch(arguments: ["sub"], workingDirectory: repo.path,
                                    connect: { fake.connect() }, environment: [:])
        #expect(fake.delegate.service.received?.arguments == ["open", repo.path + "/sub"])
        #expect(fake.delegate.service.received?.workingDirectory == repo.path + "/sub")
        #expect(result.exitCode == .repositoryError)
    }

    @Test func successActivatesTheAppAndRelaysTheReply() async throws {
        let repo = try Scratch(git: true)
        defer { repo.cleanUp() }
        let fake = OpenFakeApp(exitCode: 0)
        defer { fake.listener.invalidate() }
        var activations = 0
        let result = await OpenArm.run(
            arguments: ["open"], workingDirectory: repo.path,
            connect: { fake.connect() }, activate: { activations += 1 })
        #expect(result.exitCode == .success)
        #expect(result.stdout == OpenFakeApp.reply)
        #expect(activations == 1)
    }

    @Test func aFailedReplyDoesNotActivate() async throws {
        let repo = try Scratch(git: true)
        defer { repo.cleanUp() }
        let fake = OpenFakeApp(exitCode: 6)
        defer { fake.listener.invalidate() }
        var activations = 0
        let result = await OpenArm.run(
            arguments: ["open", "."], workingDirectory: repo.path,
            connect: { fake.connect() }, activate: { activations += 1 })
        #expect(result.exitCode == .repositoryError)
        #expect(activations == 0)
    }

    @Test func anUnreachableAppIsItsExitCode() async throws {
        let repo = try Scratch(git: true)
        defer { repo.cleanUp() }
        let result = await OpenArm.run(
            arguments: ["open"], workingDirectory: repo.path,
            connect: { throw AppConnectionError.appUnavailable },
            activate: { Issue.record("activated") })
        #expect(result.exitCode == .appUnavailable)
        #expect(result.stdout.contains("app_unavailable"))
    }
}

// MARK: - A fake app that records the open request and replies with a fixed code

private final class OpenFakeService: NSObject, AppServiceProtocol {
    struct Received: Sendable { let arguments: [String]; let workingDirectory: String }
    private let lock = NSLock()
    private var _received: Received?
    let exitCode: Int32

    init(exitCode: Int32) { self.exitCode = exitCode }

    var received: Received? { lock.withLock { _received } }

    func appPing(reply: @escaping @Sendable (String) -> Void) { reply("pong") }

    func perform(arguments: [String], workingDirectory: String, reply: @escaping @Sendable (Data, Int32) -> Void) {
        lock.withLock { _received = Received(arguments: arguments, workingDirectory: workingDirectory) }
        reply(Data(OpenFakeApp.reply.utf8), exitCode)
    }

    func performReferenceTransactionHook(
        state: String, environment: [String: String], standardInput: Data,
        workingDirectory: String, reply: @escaping @Sendable (Int32) -> Void
    ) { reply(0) }

    func performReview(request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void) { reply(Data()) }
    func performAsk(request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void) { reply(Data()) }
    func performResolve(request: Data, workingDirectory: String, reply: @escaping @Sendable (Data) -> Void) { reply(Data()) }
    func performWatch(
        request: Data, client: any WatchClientProtocol, reply: @escaping @Sendable (Data) -> Void
    ) { reply(Data()) }
}

private final class OpenFakeDelegate: NSObject, NSXPCListenerDelegate {
    let service: OpenFakeService

    init(exitCode: Int32) { service = OpenFakeService(exitCode: exitCode) }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = XPCInterfaces.appService
        connection.exportedObject = service
        connection.resume()
        return true
    }
}

private struct OpenFakeApp {
    static let reply = #"{"ok":true,"result":{"path":"\/r","window":"opened"},"schemaVersion":1}"#
    let listener: NSXPCListener
    let delegate: OpenFakeDelegate

    init(exitCode: Int32) {
        let listener = NSXPCListener.anonymous()
        let delegate = OpenFakeDelegate(exitCode: exitCode)
        listener.delegate = delegate
        listener.resume()
        self.listener = listener
        self.delegate = delegate
    }

    func connect() -> AppConnection {
        let connection = NSXPCConnection(listenerEndpoint: listener.endpoint)
        connection.remoteObjectInterface = XPCInterfaces.appService
        connection.resume()
        return AppConnection(connection: connection)
    }
}
