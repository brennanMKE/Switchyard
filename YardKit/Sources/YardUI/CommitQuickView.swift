// CommitQuickView.swift
//
// #0608 (umbrella #0605, guide §11 decision 50): Quick View -- the selected
// commit's message, files and diffs in the main window's content area, over
// the map. Space opens it from the map; ↑/↓ step the map's selection while
// it is open (the map keeps keyboard focus); Space, Esc or the Map button
// return to the map with the selection kept. The files and diffs are #0404's
// `CommitChangesView`, the same view the Show Changes window shows.

import SwiftUI
import YardGit

public struct CommitQuickView: View {
    private let target: CommitChangesTarget
    private let entry: CommitLogEntry
    private let onClose: () -> Void

    public init(target: CommitChangesTarget, entry: CommitLogEntry, onClose: @escaping () -> Void) {
        self.target = target
        self.entry = entry
        self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            // A new commit is a new view: its file selection and diff
            // options do not carry over from the previous one.
            CommitChangesView(target: target)
                .id(target)
        }
        .background(.background)
        // Focus moved into the file list (a click): Esc still returns.
        .onKeyPress(.escape) {
            onClose()
            return .handled
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.subject)
                    .font(.headline)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("quick-view-subject")
                Text("\(entry.shortOid) · \(entry.author)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                let bodyText = CommitDetailView.bodyText(
                    message: entry.message, subject: entry.subject, trailers: entry.trailers)
                if !bodyText.isEmpty {
                    Text(bodyText)
                        .font(.system(.callout, design: .monospaced))
                        .lineLimit(6)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("quick-view-body")
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Button("Map", systemImage: "chevron.backward", action: onClose)
                    .help("Return to the map (Space or Esc)")
                    .accessibilityIdentifier("quick-view-close")
                Text("↑ ↓ previous or next commit")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

/// #0608: what Quick View shows. Pure, so `swift test` pins it.
public nonisolated enum QuickViewRules {
    /// The commit Quick View shows: the selection, while open, when History
    /// has loaded it; else `nil` (nothing is shown and the map is visible).
    public static func shown(
        isOpen: Bool, selection: String?, history: [CommitLogEntry], repositoryPath: String?
    ) -> (target: CommitChangesTarget, entry: CommitLogEntry)? {
        guard isOpen, let selection, let repositoryPath,
              let entry = history.first(where: { $0.oid == selection }) else { return nil }
        return (CommitChangesTarget(repositoryPath: repositoryPath, oid: entry.oid, subject: entry.subject), entry)
    }
}
