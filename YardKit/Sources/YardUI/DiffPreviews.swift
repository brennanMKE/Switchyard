// DiffPreviews.swift
//
// #0788: a rendered Before / After for a binary change Quick Look can
// preview, and for an SVG. The view-free core: which sides a diff has, the
// bytes of each side read through git, and a static rendering of them. The
// view (`DiffPreviewView`) only draws what `load` returns.

import AppKit
import Foundation
import ImageIO
import QuickLookThumbnailing
import UniformTypeIdentifiers
import YardGit

/// One rendered side of a change.
public nonisolated struct DiffPreview: Sendable {
    /// The rendering: the image itself, or Quick Look's thumbnail.
    public let image: CGImage
    /// The most it is drawn at, in points: its pixels for a raster image
    /// (never upscaled past 1:1), the requested box for a Quick Look one.
    public let displaySize: CGSize
    /// The image's own size in pixels; `nil` for a Quick Look rendering.
    public let pixelSize: CGSize?
    /// The side's size on disk.
    public let byteCount: Int
}

/// The two sides of a previewed change: added has no `before`, deleted no
/// `after`.
public nonisolated struct DiffPreviewPair: Sendable {
    public let before: DiffPreview?
    public let after: DiffPreview?
}

nonisolated enum DiffPreviews {

    /// Larger than this, a side is not previewed: "Binary file" instead.
    static let maximumBytes = 20 * 1024 * 1024

    /// The box a Quick Look rendering is requested at, in points.
    static let quickLookBox = CGSize(width: 480, height: 480)

    /// Where one side's bytes come from.
    enum Source: Equatable, Sendable {
        /// A blob in the object database, by its full id.
        case blob(String)
        /// The file in the working tree (an unstaged change's new side).
        case workingTree
    }

    /// Which sides a change has.
    struct Sides: Equatable, Sendable {
        let before: Source?
        let after: Source?
    }

    /// One side written where Quick Look and ImageIO can read it.
    struct Materialized: Equatable, Sendable {
        let url: URL
        let byteCount: Int
    }

    /// Previewed: every binary change, and an SVG, which git reports as text.
    static func isCandidate(_ file: FileDiff) -> Bool {
        file.isBinary || isSVG(file.path)
    }

    static func isSVG(_ path: String) -> Bool {
        (path as NSString).pathExtension.lowercased() == "svg"
    }

    /// The sides, from the header's `index <old>..<new>` line (full ids:
    /// `--full-index` is pinned). An all-zero id is a side that does not
    /// exist. `nil` for a combined (`a,b..c`) block or no `index` line.
    static func sides(of file: FileDiff) -> Sides? {
        guard let line = file.headerText.split(separator: "\n").first(where: { $0.hasPrefix("index ") })
        else { return nil }
        let ids = line.dropFirst("index ".count).split(separator: " ").first ?? ""
        let parts = ids.split(separator: ".", omittingEmptySubsequences: true)
        guard parts.count == 2, !parts[0].contains(","), !parts[1].contains(",") else { return nil }
        func isZero(_ id: Substring) -> Bool { id.allSatisfy { $0 == "0" } }
        let kind = FileChangeKind.of(file)
        let before: Source? = kind == .added || isZero(parts[0]) ? nil : .blob(String(parts[0]))
        let after: Source?
        if kind == .deleted {
            after = nil
        } else {
            after = isZero(parts[1]) ? .workingTree : .blob(String(parts[1]))
        }
        guard before != nil || after != nil else { return nil }
        return Sides(before: before, after: after)
    }

    /// Writes `source`'s bytes into `directory` as `<oid>.<ext>`, keeping
    /// `path`'s extension so Quick Look picks the type. A blob id the
    /// object database lacks is the hash git computed for an unstaged
    /// working-tree file, so the working-tree file is read instead, in place.
    /// `nil` when the side is larger than `maximumBytes`.
    static func materialize(
        _ source: Source, path: String, repositoryPath: String, into directory: URL,
        maximumBytes: Int = maximumBytes, git: GitProcess = GitProcess()
    ) async throws -> Materialized? {
        if case let .blob(oid) = source {
            let size = try await git.capture(["cat-file", "-s", oid], workingDirectory: repositoryPath)
            if size.exitCode == 0, let byteCount = Int(size.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                guard byteCount <= maximumBytes else { return nil }
                let blob = try await git.run(["cat-file", "blob", oid], workingDirectory: repositoryPath)
                let ext = (path as NSString).pathExtension
                let url = directory.appendingPathComponent(ext.isEmpty ? oid : "\(oid).\(ext)")
                try blob.standardOutput.write(to: url)
                return Materialized(url: url, byteCount: blob.standardOutput.count)
            }
        }
        let top = try await git.run(["rev-parse", "--show-toplevel"], workingDirectory: repositoryPath)
        let root = URL(fileURLWithPath: top.text.trimmingCharacters(in: .newlines), isDirectory: true)
        let url = root.appendingPathComponent(path)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let byteCount = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard byteCount <= maximumBytes else { return nil }
        return Materialized(url: url, byteCount: byteCount)
    }

    /// A raster image through ImageIO at its own pixels; anything else --
    /// SVG, PDF, audio, video, documents -- through Quick Look's thumbnail.
    /// `nil` when neither can render it.
    static func render(_ side: Materialized) async -> DiffPreview? {
        let type = UTType(filenameExtension: side.url.pathExtension)
        // Decoded now, from bytes in memory: an image from a URL source
        // decodes lazily, at first draw, after `load` has removed its temp
        // file -- the VM spike's blob-side PNGs drew as an empty checkerboard
        // while the working-tree side, still on disk, drew.
        if let type, type.conforms(to: .image), !type.conforms(to: .svg),
           let data = try? Data(contentsOf: side.url),
           let source = CGImageSourceCreateWithData(data as CFData, nil),
           let image = CGImageSourceCreateImageAtIndex(
               source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) {
            let pixels = CGSize(width: image.width, height: image.height)
            return DiffPreview(image: image, displaySize: pixels, pixelSize: pixels, byteCount: side.byteCount)
        }
        // An SVG is requested at its own size, so Quick Look does not scale
        // it up to the box (measured: a 40×30 SVG comes back 600×450 for a
        // 300-point request).
        var box = quickLookBox
        if type?.conforms(to: .svg) == true, let data = try? Data(contentsOf: side.url),
           let svg = NSImage(data: data), svg.size.width > 0, svg.size.height > 0 {
            box = svg.size
        }
        let request = QLThumbnailGenerator.Request(
            fileAt: side.url, size: box, scale: 2, representationTypes: .thumbnail)
        guard let thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        else { return nil }
        let image = thumbnail.cgImage
        let drawn = CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        return DiffPreview(image: image, displaySize: drawn, pixelSize: nil, byteCount: side.byteCount)
    }

    /// Both sides of `file`, rendered. `nil` when it is not a candidate, or
    /// when a side it has is too large or renders as nothing -- the caller
    /// then shows "Binary file" (or only the text, for an SVG). The blobs go
    /// to a directory of this load's own under `Switchyard-previews`, removed
    /// when the load ends, cancelled or not: only the `CGImage` is kept.
    @concurrent
    static func load(
        _ file: FileDiff, repositoryPath: String,
        maximumBytes: Int = maximumBytes, git: GitProcess = GitProcess()
    ) async -> DiffPreviewPair? {
        guard isCandidate(file), let sides = sides(of: file) else { return nil }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Switchyard-previews", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        defer { try? FileManager.default.removeItem(at: directory) }

        func preview(_ source: Source?) async -> DiffPreview?? {
            guard let source else { return .some(nil) }
            guard let side = try? await materialize(
                source, path: file.path, repositoryPath: repositoryPath, into: directory,
                maximumBytes: maximumBytes, git: git),
                let rendered = await render(side)
            else { return nil }
            return rendered
        }
        guard let before = await preview(sides.before), let after = await preview(sides.after) else { return nil }
        return DiffPreviewPair(before: before, after: after)
    }
}
