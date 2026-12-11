// DiffPreviewsTests.swift — #0788: which sides a binary or SVG change has,
// its blobs read through git, and their rendering, against a scripted
// fixture repository with generated images.

import AppKit
import Foundation
import Testing
@testable import YardGit
@testable import YardUI

/// A `width`×`height` PNG, every pixel half-transparent.
private func png(width: Int, height: Int) throws -> Data {
    let rep = try #require(NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0))
    for x in 0..<width {
        for y in 0..<height {
            var pixel: [Int] = [200, 40, 40, 128]
            rep.setPixel(&pixel, atX: x, y: y)
        }
    }
    return try #require(rep.representation(using: .png, properties: [:]))
}

private func svg(width: Int, height: Int, fill: String) -> Data {
    Data("""
    <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)">
    <rect width="\(width)" height="\(height)" fill="\(fill)"/>
    </svg>

    """.utf8)
}

private func write(_ data: Data, _ path: String, in repo: FixtureRepository) throws {
    try data.write(to: repo.url.appendingPathComponent(path))
}

private func commitAll(_ message: String, in repo: FixtureRepository) async throws {
    try await GitProcess().run(["add", "-A"], workingDirectory: repo.url.path)
    try await GitProcess().run(["commit", "-q", "-m", message], workingDirectory: repo.url.path)
}

private func file(_ path: String, in files: [FileDiff]) throws -> FileDiff {
    try #require(files.first { $0.path == path })
}

@Test func addedThenModifiedPNGPreviewsItsSidesAtTheirOwnPixels() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    try write(try png(width: 4, height: 3), "pic.png", in: repo)
    try await commitAll("add", in: repo)
    try write(try png(width: 6, height: 5), "pic.png", in: repo)
    try await commitAll("modify", in: repo)

    let added = try file("pic.png", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD~1"))
    let addedSides = try #require(DiffPreviews.sides(of: added))
    #expect(added.isBinary)
    #expect(addedSides.before == nil)
    let firstOid = try await GitProcess().run(["rev-parse", "HEAD~1:pic.png"], workingDirectory: repo.url.path)
        .text.trimmingCharacters(in: .whitespacesAndNewlines)
    #expect(addedSides.after == .blob(firstOid))

    let modified = try file("pic.png", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD"))
    let pair = try #require(await DiffPreviews.load(modified, repositoryPath: repo.url.path))
    let before = try #require(pair.before)
    let after = try #require(pair.after)
    #expect(before.pixelSize == CGSize(width: 4, height: 3))
    #expect(after.pixelSize == CGSize(width: 6, height: 5))
    #expect(after.displaySize == CGSize(width: 6, height: 5), "drawn at most 1:1")
    #expect(after.byteCount == (try png(width: 6, height: 5)).count)
    // Drawn after `load` removed its temp files: the pixels are still there.
    #expect(try centreAlpha(of: before.image) > 0, "the blob-side image draws as nothing")
}

/// The alpha of `image`'s centre pixel, drawn into a fresh bitmap.
private func centreAlpha(of image: CGImage) throws -> UInt8 {
    var pixel: [UInt8] = [0, 0, 0, 0]
    let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return false }
        let x = -CGFloat(image.width / 2), y = -CGFloat(image.height / 2)
        context.draw(image, in: CGRect(x: x, y: y, width: CGFloat(image.width), height: CGFloat(image.height)))
        return true
    }
    try #require(drawn)
    return pixel[3]
}

@Test func deletedPNGHasOnlyABefore() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    try write(try png(width: 2, height: 2), "gone.png", in: repo)
    try await commitAll("add", in: repo)
    try await GitProcess().run(["rm", "-q", "gone.png"], workingDirectory: repo.url.path)
    try await GitProcess().run(["commit", "-q", "-m", "rm"], workingDirectory: repo.url.path)

    let deleted = try file("gone.png", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD"))
    let pair = try #require(await DiffPreviews.load(deleted, repositoryPath: repo.url.path))
    #expect(pair.before?.pixelSize == CGSize(width: 2, height: 2))
    #expect(pair.after == nil)
}

@Test func unstagedPNGReadsItsNewSideFromTheWorkingTree() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    try write(try png(width: 4, height: 3), "pic.png", in: repo)
    try await commitAll("add", in: repo)
    try write(try png(width: 8, height: 7), "pic.png", in: repo)

    let unstaged = try #require(try await loadWorkingDiffs(at: repo.url.path).file("pic.png", staged: false))
    let sides = try #require(DiffPreviews.sides(of: unstaged))
    // git hashes the working-tree file for the index line; that blob is not
    // in the object database, so the file itself is read.
    guard case let .blob(newOid)? = sides.after else {
        Issue.record("expected a blob id for the new side, got \(String(describing: sides.after))")
        return
    }
    let probe = try await GitProcess().capture(["cat-file", "-e", newOid], workingDirectory: repo.url.path)
    #expect(probe.exitCode != 0)

    let pair = try #require(await DiffPreviews.load(unstaged, repositoryPath: repo.url.path))
    #expect(pair.before?.pixelSize == CGSize(width: 4, height: 3))
    #expect(pair.after?.pixelSize == CGSize(width: 8, height: 7))
}

@Test func materializeWritesTheBlobUnderItsIdWithThePathsExtension() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    let bytes = try png(width: 3, height: 3)
    try write(bytes, "pic.png", in: repo)
    try await commitAll("add", in: repo)
    let oid = try await GitProcess().run(["rev-parse", "HEAD:pic.png"], workingDirectory: repo.url.path)
        .text.trimmingCharacters(in: .whitespacesAndNewlines)
    let directory = repo.url.appendingPathComponent("build-previews")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let side = try #require(try await DiffPreviews.materialize(
        .blob(oid), path: "pic.png", repositoryPath: repo.url.path, into: directory))
    #expect(side.url.lastPathComponent == "\(oid).png")
    #expect(try Data(contentsOf: side.url) == bytes)
    #expect(side.byteCount == bytes.count)

    let tooLarge = try await DiffPreviews.materialize(
        .blob(oid), path: "pic.png", repositoryPath: repo.url.path, into: directory, maximumBytes: bytes.count - 1)
    #expect(tooLarge == nil)
}

@Test func aSideLargerThanTheLimitFallsBackToBinaryFile() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    try write(try png(width: 4, height: 3), "pic.png", in: repo)
    try await commitAll("add", in: repo)
    let added = try file("pic.png", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD"))

    #expect(await DiffPreviews.load(added, repositoryPath: repo.url.path, maximumBytes: 10) == nil)
    #expect(await DiffPreviews.load(added, repositoryPath: repo.url.path) != nil)
}

@Test func aBinaryQuickLookCannotRenderFallsBackToBinaryFile() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    try write(Data([0, 1, 2, 3, 255, 0, 7]), "blob.bin", in: repo)
    try await commitAll("add", in: repo)
    let added = try file("blob.bin", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD"))

    #expect(added.isBinary)
    #expect(DiffPreviews.isCandidate(added))
    #expect(await DiffPreviews.load(added, repositoryPath: repo.url.path) == nil)
}

@Test func anSVGIsATextDiffThatStillPreviewsBothSides() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    try write(svg(width: 40, height: 30, fill: "red"), "icon.svg", in: repo)
    try await commitAll("add", in: repo)
    try write(svg(width: 40, height: 30, fill: "blue"), "icon.svg", in: repo)
    try await commitAll("modify", in: repo)

    let modified = try file("icon.svg", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD"))
    #expect(!modified.isBinary)
    #expect(!modified.hunks.isEmpty, "the text diff is kept")
    #expect(DiffPreviews.isCandidate(modified))

    let pair = try #require(await DiffPreviews.load(modified, repositoryPath: repo.url.path))
    let after = try #require(pair.after)
    #expect(pair.before != nil)
    #expect(after.pixelSize == nil, "rendered by Quick Look")
    // Requested at the SVG's own 40×30, so never upscaled to the 480-point box.
    #expect(after.displaySize.width > 0 && after.displaySize.width <= 40)
    #expect(after.displaySize.height > 0 && after.displaySize.height <= 30)
}

@Test func aTextFileIsNotPreviewed() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    try write(Data("hello\n".utf8), "notes.txt", in: repo)
    try await commitAll("add", in: repo)
    let added = try file("notes.txt", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD"))

    #expect(!DiffPreviews.isCandidate(added))
    #expect(await DiffPreviews.load(added, repositoryPath: repo.url.path) == nil)
}

@Test func sidesReadTheIndexLine() {
    let old = String(repeating: "a", count: 40)
    let new = String(repeating: "b", count: 40)
    let zero = String(repeating: "0", count: 40)
    func diff(_ header: String) -> FileDiff {
        FileDiff(path: "p.png", oldMode: nil, newMode: nil, isBinary: true,
                 headerText: "diff --git a/p.png b/p.png\n" + header, hunks: [])
    }
    #expect(DiffPreviews.sides(of: diff("index \(old)..\(new) 100644\n"))
        == .init(before: .blob(old), after: .blob(new)))
    #expect(DiffPreviews.sides(of: diff("new file mode 100644\nindex \(zero)..\(new)\n"))
        == .init(before: nil, after: .blob(new)))
    #expect(DiffPreviews.sides(of: diff("deleted file mode 100644\nindex \(old)..\(zero)\n"))
        == .init(before: .blob(old), after: nil))
    #expect(DiffPreviews.sides(of: diff("index \(old)..\(zero) 100644\n"))
        == .init(before: .blob(old), after: .workingTree))
    #expect(DiffPreviews.sides(of: diff("index \(old),\(old)..\(new)\n")) == nil, "a combined block")
    #expect(DiffPreviews.sides(of: diff("")) == nil)
}

@Test func aPDFIsPreviewedThroughQuickLook() async throws {
    let repo = try FixtureRepository()
    defer { repo.destroy() }
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 200, height: 100)
    let consumer = try #require(CGDataConsumer(data: data))
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    context.beginPDFPage(nil)
    context.fill(CGRect(x: 10, y: 10, width: 50, height: 50))
    context.endPDFPage()
    context.closePDF()
    try write(data as Data, "page.pdf", in: repo)
    try await commitAll("add", in: repo)
    let added = try file("page.pdf", in: try await loadCommitDiff(at: repo.url.path, revision: "HEAD"))

    let pair = try #require(await DiffPreviews.load(added, repositoryPath: repo.url.path))
    let after = try #require(pair.after)
    #expect(pair.before == nil)
    #expect(after.pixelSize == nil)
    #expect(after.displaySize.width > 0 && after.displaySize.width <= DiffPreviews.quickLookBox.width)
}
