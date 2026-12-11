// main.swift

import Foundation
import YardKit

let arguments = Array(CommandLine.arguments.dropFirst())
let workingDirectory = FileManager.default.currentDirectoryPath

// #0743: plain text by default, JSON only with a global `--json` (guide §11
// decision 6). `dispatch` always produces the JSON envelope — the contract,
// and what the app sends over XPC — and the plain text is rendered here, in
// the CLI process, from that same envelope.
let wantsJSON = PlainTextOutput.wantsJSON(arguments)
let watchSink: @Sendable (String) -> Void
if wantsJSON {
    watchSink = WatchArm.standardOutputSink
} else {
    let streamArguments = arguments
    watchSink = { line in
        WatchArm.standardOutputSink(PlainTextOutput.renderStreamLine(line, arguments: streamArguments))
    }
}
var result = await dispatch(
    arguments: arguments, workingDirectory: workingDirectory, emitWatch: watchSink)

if !wantsJSON {
    let rendered = PlainTextOutput.render(stdout: result.stdout, stderr: result.stderr, arguments: arguments)
    result = (stdout: rendered.stdout, stderr: rendered.stderr, exitCode: result.exitCode)
}

if !result.stderr.isEmpty {
    FileHandle.standardError.write(Data(result.stderr.utf8))
    fflush(stderr)
}

// #0741: every envelope ends with a newline, so a shell prompt does not
// land on the JSON's line (zsh marks a missing one with `%`). Help and
// version text already end with one; nothing gets a second.
var output = result.stdout
if !output.isEmpty, !output.hasSuffix("\n") {
    output += "\n"
}
FileHandle.standardOutput.write(Data(output.utf8))
fflush(stdout)

exit(Int32(result.exitCode.rawValue))
