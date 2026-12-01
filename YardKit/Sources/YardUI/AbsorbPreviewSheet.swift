// AbsorbPreviewSheet.swift
//
// #0628 (guide §11 decision 50): Fix Up into Earlier Commits… — the sheet
// plans the fix-up with a dry run and lists, per earlier commit, the staged
// hunks it would receive, and the hunks that stay staged and why. Fix Up
// sends `.absorb` back to the Changes view, which runs it through
// `runWorkingChange` like every other Changes-view mutation: one journal
// entry, so Edit ▸ Undo Absorb reverses it. Semantic colours only, so it
// reads in Light and Dark.

import SwiftUI

public struct AbsorbPreviewSheet: View {
    private let repositoryPath: String
    private let onConfirm: (WorkingChange) -> Void
    private let onCancel: () -> Void

    @State private var preview: AbsorbPreview?
    @State private var loadError: String?

    public init(
        repositoryPath: String,
        onConfirm: @escaping (WorkingChange) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.repositoryPath = repositoryPath
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fix Up into Earlier Commits")
                .font(.headline)
            content
                .frame(minHeight: 120, maxHeight: 360)
            Text("Each staged hunk is folded into the commit that last touched its lines, and the branch is rewritten from there. Edit ▸ Undo Absorb puts everything back.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(preview?.confirmTitle ?? "Fix Up") { onConfirm(.absorb) }
                    .keyboardShortcut(.defaultAction)
                    .disabled((preview?.movedCount ?? 0) == 0)
                    .accessibilityIdentifier("absorb-confirm")
            }
        }
        .padding(20)
        .frame(width: 520)
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if let loadError {
            Text(loadError)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let preview {
            VStack(alignment: .leading, spacing: 8) {
                Text(preview.summary)
                    .accessibilityIdentifier("absorb-summary")
                List {
                    ForEach(preview.targets) { target in
                        Section {
                            ForEach(target.hunks) { hunkRow($0) }
                        } header: {
                            HStack(spacing: 6) {
                                Text(target.shortID)
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Text(target.subject)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("absorb-target-\(target.shortID)")
                        }
                    }
                    if !preview.leftStaged.isEmpty {
                        Section("Stays staged") {
                            ForEach(preview.leftStaged) { leftover in
                                VStack(alignment: .leading, spacing: 2) {
                                    hunkRow(leftover.hunk)
                                    Text(leftover.reason)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .listStyle(.bordered)
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func hunkRow(_ hunk: AbsorbPreview.HunkLine) -> some View {
        HStack(spacing: 8) {
            Text(hunk.path)
            Text(hunk.header)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("absorb-hunk-\(hunk.id)")
    }

    private func load() async {
        do {
            preview = try await loadAbsorbPreview(at: repositoryPath)
        } catch is CancellationError {
            // The sheet closed before the plan arrived.
        } catch {
            loadError = String(describing: error)
        }
    }
}
