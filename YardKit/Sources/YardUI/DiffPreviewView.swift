// DiffPreviewView.swift
//
// #0788: a previewed change's Before and After, side by side. Each side is
// drawn over a checkerboard of two adaptive colours so transparency reads in
// Light and Dark, scaled to fit the pane and never past its own size.

import SwiftUI

struct DiffPreviewView: View {
    let pair: DiffPreviewPair
    /// The file's path, in each side's accessibility identifier.
    let path: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if let before = pair.before {
                side(before, title: "Before", identifier: "diff-preview-before-\(path)")
            }
            if let after = pair.after {
                side(after, title: "After", identifier: "diff-preview-after-\(path)")
            }
        }
        .padding(.vertical, 4)
    }

    private func side(_ preview: DiffPreview, title: String, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.callout)
                .fontWeight(.semibold)
            Image(decorative: preview.image, scale: CGFloat(preview.image.width) / max(preview.displaySize.width, 1))
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: preview.displaySize.width, maxHeight: preview.displaySize.height)
                .background(Checkerboard())
                .overlay(Rectangle().strokeBorder(Color(nsColor: .separatorColor)))
                .accessibilityElement()
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel("\(title) \(Self.caption(preview))")
                .accessibilityIdentifier(identifier)
            Text(Self.caption(preview))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "64 × 48 px · 1.2 KB", or the byte size alone for a Quick Look
    /// rendering, which has no pixel size of its own.
    nonisolated static func caption(_ preview: DiffPreview) -> String {
        let bytes = ByteCountFormatter.string(fromByteCount: Int64(preview.byteCount), countStyle: .file)
        guard let pixels = preview.pixelSize else { return bytes }
        return "\(Int(pixels.width)) × \(Int(pixels.height)) px · \(bytes)"
    }
}

/// Eight-point squares of two adaptive colours, behind a preview.
private struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let cell: CGFloat = 8
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(nsColor: .textBackgroundColor)))
            var squares = Path()
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = row.isMultiple(of: 2) ? 0 : cell
                while x < size.width {
                    squares.addRect(CGRect(x: x, y: y, width: cell, height: cell))
                    x += cell * 2
                }
                y += cell
                row += 1
            }
            context.fill(squares, with: .color(Color(nsColor: .quaternaryLabelColor)))
        }
    }
}
