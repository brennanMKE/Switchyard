// TopLevelCommandListTests.swift — `switchyard --help` lists every command (#0707)

import Foundation
import Testing
@testable import YardKit

@Suite("#0707: top-level help lists every subcommand")
struct TopLevelCommandListTests {

    static let subcommands: [CommandSpec] = CommandRegistry.all.filter {
        $0.name != CommandRegistry.switchyardSpec.name
    }

    @Test func helpStartsWithTheTopLevelSpecsOwnHelp() {
        let help = runYard(arguments: ["--help"])
        #expect(help.exitCode == .success)
        #expect(help.stderr == "")
        #expect(help.stdout.hasPrefix(renderHelp(for: CommandRegistry.switchyardSpec)))
        #expect(help.stdout == renderTopLevelHelp())
    }

    @Test("--help lists the command with its summary", arguments: subcommands.map(\.name))
    func listsCommand(name: String) throws {
        let spec = try #require(CommandRegistry.all.first { $0.name == name })
        let line = "\n    \(spec.name)\t\(spec.summary)\n"
        #expect(runYard(arguments: ["--help"]).stdout.contains(line), "missing: \(line)")
    }

    @Test func commandsAreListedInRegistryOrderUnderOneHeading() throws {
        let help = runYard(arguments: ["--help"]).stdout
        let heading = try #require(help.range(of: "\nCommands:\n"))
        var cursor = heading.upperBound
        for spec in Self.subcommands {
            let line = try #require(
                help.range(of: "    \(spec.name)\t\(spec.summary)\n", range: cursor..<help.endIndex),
                "\(spec.name) is missing or out of registry order")
            cursor = line.upperBound
        }
        #expect(!help.contains("\n    switchyard\t"), "the program itself is not a subcommand")
    }

    @Test func helpNamesSkillAndSchemaAsWaysToGetMore() {
        let help = runYard(arguments: ["--help"]).stdout
        #expect(help.contains("\nMore:\n"))
        #expect(help.contains("\n    switchyard skill\t"))
        #expect(help.contains("\n    switchyard schema\t"))
    }

    @Test func shortFormPrintsTheSameList() {
        #expect(runYard(arguments: ["-h"]).stdout == runYard(arguments: ["--help"]).stdout)
    }
}
