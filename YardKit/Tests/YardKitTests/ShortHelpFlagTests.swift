// ShortHelpFlagTests.swift — `switchyard -h` is `--help` (#0706)

import Foundation
import Testing
@testable import YardKit

private actor ShortHelpConnectCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

@Suite("#0706: -h is the short form of --help")
struct ShortHelpFlagTests {

    @Test func shortHelpPrintsExactlyWhatLongHelpPrints() {
        let short = runYard(arguments: ["-h"])
        let long = runYard(arguments: ["--help"])
        #expect(short.exitCode == .success)
        #expect(short.stderr == "")
        #expect(short.stdout == long.stdout)
        #expect(short.stdout.hasPrefix("switchyard — "))
    }

    /// Every argument-less flag `switchyardSpec` advertises, in both its long
    /// and short form. `--agent <name>` takes a value and is extracted by
    /// `AgentFlag` before routing, so it is not a command on its own; nor is
    /// the global `--json` (#0743), which `removingGlobalJSONFlag` strips
    /// before routing.
    static let advertisedForms: [String] = {
        var forms: [String] = []
        for flag in CommandRegistry.switchyardSpec.flags where flag.argument == nil && flag.long != "json" {
            forms.append("--" + flag.long)
            if let short = flag.short { forms.append("-\(short)") }
        }
        return forms
    }()

    @Test func advertisedFormsAreTheFourExpected() {
        #expect(Set(Self.advertisedForms) == ["--help", "-h", "--version", "-v"])
    }

    @Test("every advertised top-level flag is answered locally", arguments: advertisedForms)
    func advertisedFlagIsAnsweredLocally(form: String) async {
        #expect(route([form]) == .local)
        let counter = ShortHelpConnectCounter()
        let result = await dispatch(arguments: [form], workingDirectory: "/") {
            await counter.increment()
            throw AppConnectionError.appUnavailable
        }
        #expect(await counter.count == 0, "\(form) must never reach for the app")
        #expect(result.exitCode == .success, "\(form) exited \(result.exitCode.rawValue)")
        #expect(result.stderr == "")
    }
}
