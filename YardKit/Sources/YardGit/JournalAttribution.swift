// JournalAttribution.swift

import Foundation

/// Who the journal entries written in the current scope are attributed to,
/// when their caller names nobody (#0646).
///
/// The app binds `agent` around one `switchyard` invocation
/// (`runEngineCommand`, from the `--agent` the CLI forwards), and
/// `JournalCheckpoint.writeEntry` — the one place an entry's metadata is
/// built — records it when its own `agent` argument is `nil`. A task-local
/// rather than an `agent:` parameter on every engine operation: forty-odd
/// public entry points would otherwise each grow one, and an operation that
/// forgot to forward it would silently record nobody.
///
/// `TaskLocal.withValue`'s synchronous form binds on the calling thread
/// when there is no task — which is how the app's XPC handler calls
/// `runEngineCommand` — and the binding ends with the closure, so nothing
/// leaks into the next invocation.
public enum JournalAttribution {
    @TaskLocal public static var agent: JournalEntryMetadata.Agent?
}
