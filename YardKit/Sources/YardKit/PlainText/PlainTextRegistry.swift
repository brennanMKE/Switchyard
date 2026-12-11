// PlainTextRegistry.swift — every command's plain-text renderer, by name (#0743).

/// The one central list. Swift cannot discover conformers at run time, so
/// every command is listed here ONCE, now, with a stub file of its own in
/// `Commands/` — a #0742 child edits only its own file, never this one.
/// `PlainTextRegistryTests` pins that every remote command has an entry.
enum PlainTextRegistry {
    static let renderers: [any PlainTextRenderer.Type] = [
        NoopPlainText.self,
        OpenPlainText.self,
        WhereamiPlainText.self,
        StatusPlainText.self,
        ConflictsPlainText.self,
        WtPlainText.self,
        WtWherePlainText.self,
        HunksPlainText.self,
        LogPlainText.self,
        GraphPlainText.self,
        VerifyPlainText.self,
        AbsorbPlainText.self,
        SplitPlainText.self,
        RewordPlainText.self,
        DropPlainText.self,
        ReorderPlainText.self,
        RevertPlainText.self,
        CherryPickPlainText.self,
        MergePlainText.self,
        RewriteDiffPlainText.self,
        RererePlainText.self,
        ReviewPlainText.self,
        AskPlainText.self,
        ResolvePlainText.self,
        WatchPlainText.self,
        TagPlainText.self,
        BranchPlainText.self,
        RebaseOntoPlainText.self,
        SetTipPlainText.self,
        StagePlainText.self,
        UnstagePlainText.self,
        CommitPlainText.self,
        DiscardPlainText.self,
        FetchPlainText.self,
        PullPlainText.self,
        PushPlainText.self,
        StashPlainText.self,
        UndoPlainText.self,
        RedoPlainText.self,
        SwitchPlainText.self,
        FileHistoryPlainText.self,
        BlamePlainText.self,
        RemotePlainText.self,
    ]

    private static let byCommand: [String: any PlainTextRenderer.Type] =
        Dictionary(uniqueKeysWithValues: renderers.map { ($0.command, $0) })

    static func renderer(for command: String) -> (any PlainTextRenderer.Type)? {
        byCommand[command]
    }
}
