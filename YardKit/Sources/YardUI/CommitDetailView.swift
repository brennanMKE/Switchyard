// CommitDetailView.swift

import SwiftUI
import YardGit

/// The Detail pane's content for a selected commit (#0082): its metadata,
/// then the paths it changed and a Show Changes button (#0403) that opens
/// the diff in its own window (#0406). `ContentView` owns loading `files`
/// (`loadCommitDiff`, `RepositoryLoader.swift`) and passes the result in
/// here separately from `entry`, because the diff loads asynchronously off
/// the History selection while `entry`'s metadata is already in hand from
/// `CommitLogEntry`.
public struct CommitDetailView: View {
    private let entry: CommitLogEntry
    /// `nil` while the diff is loading; `[]` for a genuinely empty diff
    /// (e.g. an `--allow-empty` commit) once loaded.
    private let files: [FileDiff]?
    /// Set when `loadCommitDiff` throws.
    private let diffError: String?
    /// #0403: opens this commit's changes window (#0406). `nil` hides the
    /// Show Changes button.
    private let onShowChanges: (() -> Void)?
    /// #0518: Show History and Blame on a changed file, at this commit
    /// (guide §11 decision 39). `nil` offers neither.
    private let onInspect: ((FileInspectorTarget) -> Void)?

    public init(entry: CommitLogEntry, files: [FileDiff]?, diffError: String?,
                onShowChanges: (() -> Void)? = nil,
                onInspect: ((FileInspectorTarget) -> Void)? = nil) {
        self.entry = entry
        self.files = files
        self.diffError = diffError
        self.onShowChanges = onShowChanges
        self.onInspect = onInspect
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                metadata
                Divider()
                diffContent
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Metadata

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(entry.subject)
                .font(.headline)
                .textSelection(.enabled)

            // The body WITHOUT the subject line (it is the headline above —
            // rendering `message` verbatim shows the subject twice) and
            // WITHOUT the trailer block (surfaced separately below — the raw
            // message's trailer paragraph would duplicate it).
            let bodyText = Self.bodyText(
                message: entry.message, subject: entry.subject, trailers: entry.trailers)
            if !bodyText.isEmpty {
                Text(bodyText)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("commit-detail-body")
            }

            HStack(spacing: 8) {
                Text(entry.shortOid)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    // #0625: the spike reads which commit Show in Map selected.
                    .accessibilityIdentifier("commit-detail-oid")
                Text(entry.author)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("commit-detail-author")
                // #0636: an unsigned commit says nothing about signatures.
                if let signature = Self.signatureLabel(entry.signatureStatus) {
                    Text(signature)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("commit-detail-signature")
                }
            }

            // #0644: the author date, absolute — the map bubble already shows
            // it relative (#0641). Its own line: on the id/author line it
            // squeezed the id and author into two-line wraps in the narrow pane.
            if let date = Self.dateLabel(authorTime: entry.authorTime) {
                Text(date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("commit-detail-date")
            }

            if !entry.refs.isEmpty {
                Text(entry.refs)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !entry.trailers.isEmpty {
                trailers
            }
        }
    }

    /// Trailers surfaced distinctly from the message body -- agent
    /// provenance (`Agent-Name:` and its kin) is recorded precisely, so a
    /// human can see it as data rather than reading it out of prose.
    private var trailers: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Trailers")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(Array(entry.trailers.enumerated()), id: \.offset) { _, trailer in
                Text(trailer.description)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .accessibilityIdentifier("commit-detail-trailer")
            }
        }
    }

    /// The commit body minus the subject line and minus the trailer block:
    /// the subject is the headline above and the trailers are surfaced as
    /// data below — rendering either twice is the noise a reviewer reads
    /// past. The trailer block is the message's final paragraph when every
    /// line of it also appears in `trailers`. #0636: a message that is only
    /// a subject and trailers has no paragraph break left once the subject
    /// is dropped, so the whole remainder is that final paragraph.
    public nonisolated static func bodyText(message: String, subject: String,
                                            trailers: [Trailer]) -> String {
        var text = message
        if text.hasPrefix(subject) {
            text = String(text.dropFirst(subject.count))
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trailers.isEmpty else { return text }
        let trailerStart = text.range(of: "\n\n", options: .backwards)
        let tail = trailerStart.map { String(text[$0.upperBound...]) } ?? text
        let tailLines = tail.split(separator: "\n")
        let trailerLines = trailers.map(\.description)
        guard !tailLines.isEmpty, tailLines.allSatisfy({ line in
            trailerLines.contains { $0.contains(String(line)) }
        }) else {
            return text
        }
        let kept = trailerStart.map { String(text[..<$0.lowerBound]) } ?? ""
        return kept.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// #0644: the commit's author date (`CommitLogEntry.authorTime`, Unix
    /// seconds) as an absolute date and time — "Nov 14, 2023 at 10:13 PM" in
    /// en_US — or `nil` for an entry built without one (previews, tests).
    /// `locale` and `timeZone` exist so tests can pin the output.
    public nonisolated static func dateLabel(authorTime: Int?,
                                             locale: Locale = .autoupdatingCurrent,
                                             timeZone: TimeZone = .autoupdatingCurrent) -> String? {
        guard let authorTime else { return nil }
        let style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: timeZone)
        return Date(timeIntervalSince1970: TimeInterval(authorTime)).formatted(style)
    }

    /// #0636: the signature row's text, or `nil` for an unsigned commit —
    /// the row appears only when there is a signature to describe.
    public nonisolated static func signatureLabel(_ status: SignatureStatus) -> String? {
        switch status {
        case .noSig: nil
        case .good: "Good signature"
        case .goodUntrusted: "Good signature (untrusted)"
        case .bad: "Bad signature"
        case .expiredSignature: "Good signature (expired)"
        case .expiredKey: "Good signature (expired key)"
        case .revokedKey: "Good signature (revoked key)"
        case .cannotCheck: "Signature not checked"
        case .unknown: "Unknown signature status"
        }
    }

    // MARK: - Diff

    @ViewBuilder
    private var diffContent: some View {
        if let diffError {
            Text("Couldn't load diff: \(diffError)")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if let files {
            if files.isEmpty {
                Text("This commit introduced no changes.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(Self.changedFilesSummary(count: files.count))
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if let onShowChanges {
                            Button("Show Changes") { onShowChanges() }
                        }
                    }
                    // #0577: a merge lists what it brought into its branch —
                    // `loadCommitDiff`'s first-parent diff — and says so.
                    if let caption = Self.diffCaption(parentCount: entry.parents.count) {
                        Text(caption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    // #0403: paths only; the diff itself lives in the
                    // changes window (#0404, #0406).
                    ForEach(files, id: \.path) { file in
                        Label(file.path, systemImage: FileChangeKind.of(file).systemImage)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(file.path)
                            .accessibilityIdentifier("commit-file-\(file.path)")
                            .contextMenu {
                                if let onInspect {
                                    let target = FileInspectorTarget.forCommitFile(
                                        file, oid: entry.oid, mode: .history)
                                    Button("Show History") { onInspect(target) }
                                    Button("Blame") { onInspect(target.with(.blame)) }
                                        .disabled(target.blameUnavailable != nil)
                                }
                            }
                    }
                }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    /// #0577: the line under a merge commit's file list — `nil` for a root
    /// or ordinary commit, whose diff needs no qualifier.
    public nonisolated static func diffCaption(parentCount: Int) -> String? {
        parentCount > 1 ? "Compared with the first parent: what this merge brought in" : nil
    }

    /// #0403: "1 changed file" / "N changed files".
    public nonisolated static func changedFilesSummary(count: Int) -> String {
        count == 1 ? "1 changed file" : "\(count) changed files"
    }
}

#Preview {
    CommitDetailView(
        entry: CommitLogEntry(
            oid: "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2",
            parents: ["0000000000000000000000000000000000000a"],
            author: "Ada Lovelace",
            refs: "HEAD -> main",
            signatureStatus: .good,
            message: "Add the Detail pane",
            trailers: []
        ),
        files: [
            FileDiff(
                path: "Sources/Example.swift",
                oldMode: nil,
                newMode: nil,
                isBinary: false,
                headerText: "diff --git a/Sources/Example.swift b/Sources/Example.swift\n",
                hunks: [
                    Hunk(
                        id: "abc123",
                        path: "Sources/Example.swift",
                        oldStart: 1, oldCount: 2, newStart: 1, newCount: 3,
                        header: "@@ -1,2 +1,3 @@",
                        body: [" line one", "+line two (added)", " line three"]
                    ),
                ]
            ),
        ],
        diffError: nil
    )
}
