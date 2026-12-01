// WorkingChangesRow.swift
//
// #0446: the History pane's first row — "Uncommitted Changes" — which
// selects the Detail pane's Changes view (guide §11 decision 30). The
// branch map has no row above its tips to put it in, so it sits pinned
// above the map, the way other clients put the working tree above HEAD.

import SwiftUI

public struct WorkingChangesRow: View {
    /// How many files `git status` lists; 0 reads "Working tree clean".
    private let fileCount: Int
    /// #0610: the counts the header strip carried until the status line
    /// replaced it — staged, unstaged and untracked, from `WhereAmI`.
    private let staged: Int
    private let unstaged: Int
    private let untracked: Int
    /// Whether the Changes view is what the Detail pane shows.
    private let isSelected: Bool
    private let onSelect: () -> Void

    public init(
        fileCount: Int, staged: Int = 0, unstaged: Int = 0, untracked: Int = 0,
        isSelected: Bool, onSelect: @escaping () -> Void
    ) {
        self.fileCount = fileCount
        self.staged = staged
        self.unstaged = unstaged
        self.untracked = untracked
        self.isSelected = isSelected
        self.onSelect = onSelect
    }

    /// The row's secondary text. Pure and public so it is unit-tested.
    /// #0610: the non-zero counts of staged, unstaged and untracked files,
    /// in that order, joined by " · "; the file count only when all three
    /// are zero but `git status` still lists something.
    public nonisolated static func countText(
        fileCount: Int, staged: Int = 0, unstaged: Int = 0, untracked: Int = 0
    ) -> String {
        if fileCount == 0 { return "Working tree clean" }
        let parts = [(staged, "staged"), (unstaged, "unstaged"), (untracked, "untracked")]
            .filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)" }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        return fileCount == 1 ? "1 changed file" : "\(fileCount) changed files"
    }

    public var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: fileCount == 0 ? "checkmark.circle" : "pencil.circle.fill")
                    .foregroundStyle(fileCount == 0 ? Color.secondary : Color.accentColor)
                Text("Uncommitted Changes")
                    .fontWeight(isSelected ? .semibold : .regular)
                Spacer()
                Text(Self.countText(
                    fileCount: fileCount, staged: staged, unstaged: unstaged, untracked: untracked))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("working-changes-row")
        .help("Show the changes not yet committed")
    }
}
