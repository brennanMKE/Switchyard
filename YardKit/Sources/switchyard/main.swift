// main.swift

import Foundation
import YardKit

let arguments = Array(CommandLine.arguments.dropFirst())
let workingDirectory = FileManager.default.currentDirectoryPath
let result = await dispatch(arguments: arguments, workingDirectory: workingDirectory)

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
