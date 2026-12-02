// HistorySearchResults.swift
//
// #0631 (umbrella #0629, guide §11 decision 50): while the History filter
// has text, its matches show as a column of rows -- subject, author, date --
// beside the map. A commit list is for search results only; the map stays
// the view. Clicking a row selects that commit and scrolls the map to it.
// `HistorySearchResultRow` says what a row prints and is pure, so
// `swift test` pins it; `HistorySearchResultsColumn` draws the column.

import SwiftUI
import YardGit

/// What one search-result row prints.
public nonisolated struct HistorySearchResultRow: Equatable, Identifiable, Sendable {
    public let oid: String
    public let subject: String
    public let author: String
    /// The author date relative to `now`, abbreviated as the map bubble
    /// has it (#0641); `nil` when the entry carries no author time.
    public let date: String?

    public var id: String { oid }

    public init(entry: CommitLogEntry, now: Date = Date()) {
        oid = entry.oid
        subject = entry.subject
        author = entry.author
        date = entry.authorTime.map { time in
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .abbreviated
            return formatter.localizedString(
                for: Date(timeIntervalSince1970: TimeInterval(time)), relativeTo: now)
        }
    }

    /// The row's VoiceOver label and the spike's handle: "subject, author,
    /// date". Deliberately not the map node's "…, by <author>" form, so the
    /// UI tests' `historyRows(containing:)` never finds a result row.
    public var accessibilityLabel: String {
        ([subject, author] + (date.map { [$0] } ?? [])).joined(separator: ", ")
    }

    /// One row per match, in the matches' order (History's order), skipping
    /// any oid the loaded history does not hold.
    public static func rows(
        matchOids: [String], entriesByOid: [String: CommitLogEntry], now: Date = Date()
    ) -> [HistorySearchResultRow] {
        matchOids.compactMap { oid in entriesByOid[oid].map { HistorySearchResultRow(entry: $0, now: now) } }
    }
}

/// The column of result rows beside the map. `onSelect` runs for a click;
/// the caller selects the commit and scrolls the map to it.
struct HistorySearchResultsColumn: View {
    let rows: [HistorySearchResultRow]
    /// True while git runs a Paths/Content search: no "No matching commits"
    /// before it answers.
    let searching: Bool
    let selection: String?
    let onSelect: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        resultRow(row)
                        Divider()
                    }
                }
            }
            .overlay {
                if rows.isEmpty && !searching {
                    Text("No matching commits")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            // ⌘G stepping or a click on the map moves the selection; keep its
            // row in view.
            .onChange(of: selection) { _, oid in
                guard let oid, rows.contains(where: { $0.oid == oid }) else { return }
                withAnimation { proxy.scrollTo(oid) }
            }
        }
        .background(.background)
        .accessibilityIdentifier("history-search-results")
    }

    private func resultRow(_ row: HistorySearchResultRow) -> some View {
        let isSelected = row.oid == selection
        return Button {
            onSelect(row.oid)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.subject)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: 6) {
                    Text(row.author)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let date = row.date {
                        Text(date)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Color.accentColor.opacity(0.25) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(row.oid)
        // One element per row: its texts must not surface as separate static
        // texts, or a spike's exact-subject query (the Detail headline after
        // ⌘G, #0402/#0525) would find the row instead.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("history-search-result")
        .help(row.subject)
    }
}
