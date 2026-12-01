// BranchColors.swift
//
// #0366: one colour per branch, the same colour on every refresh, every
// launch and every machine, independent of which lane column the branch
// happens to occupy. Ownership says which branch a commit (and so an edge)
// belongs to; the colour is a pure function of the branch's name.

import AppKit
import SwiftUI
import YardGit

/// #0639: a colour with an explicit light and an explicit dark sRGB value,
/// chosen to a measured contrast target (BranchColorContrastTests) rather
/// than inherited from a system colour whose light variant may fail it.
/// `color` follows the window's appearance live, like a system colour.
public nonisolated struct PaletteColor: Hashable, Sendable {
    /// `0xRRGGBB`, opaque, in sRGB.
    public let light: UInt32
    public let dark: UInt32

    public init(light: UInt32, dark: UInt32) {
        self.light = light
        self.dark = dark
    }

    /// An `NSColor` that resolves to `dark` under any dark appearance (Dark,
    /// Dark with Increase Contrast) and to `light` otherwise, at draw time.
    public var nsColor: NSColor {
        let light = Self.srgb(light), dark = Self.srgb(dark)
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }

    public var color: Color { Color(nsColor: nsColor) }

    private static func srgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// A branch tip the History pane colours by.
public nonisolated struct BranchTip: Hashable, Sendable {
    /// Short name: `main`, `origin/main`, or `HEAD` for a detached `HEAD`.
    public let name: String
    public let oid: String
    public let isRemote: Bool

    public init(name: String, oid: String, isRemote: Bool) {
        self.name = name
        self.oid = oid
        self.isRemote = isRemote
    }

    /// The name the colour is derived from. A remote-tracking branch drops
    /// its remote segment, so `origin/feature` is drawn in `feature`'s
    /// colour -- the dash (#0368) is what tells them apart.
    public var colorKey: String {
        guard isRemote, let slash = name.firstIndex(of: "/") else { return name }
        return String(name[name.index(after: slash)...])
    }
}

public nonisolated enum BranchOwnership {
    private static let heads = "refs/heads/"
    private static let remotes = "refs/remotes/"

    /// Tips in claiming order: a detached `HEAD`, then `HEAD`'s branch, then
    /// the other local branches by name, then remote-tracking branches by
    /// name. Earlier tips win shared history, so `main` owns its own
    /// first-parent line even where a feature branch also reaches it.
    public static func tips(from refs: RefSnapshot) -> [BranchTip] {
        var result: [BranchTip] = []
        var headBranch: String?
        switch refs.head {
        case let .symbolic(target) where target.hasPrefix(heads):
            headBranch = String(target.dropFirst(heads.count))
        case let .detached(oid):
            result.append(BranchTip(name: "HEAD", oid: oid, isRemote: false))
        default:
            break
        }
        result += refs.refs
            .filter { $0.name.hasPrefix(heads) }
            .map { BranchTip(name: String($0.name.dropFirst(heads.count)), oid: $0.oid, isRemote: false) }
            .sorted { ($0.name == headBranch ? 0 : 1, $0.name) < ($1.name == headBranch ? 0 : 1, $1.name) }
        result += refs.refs
            .filter { $0.name.hasPrefix(remotes) && !$0.name.hasSuffix("/HEAD") }
            .map { BranchTip(name: String($0.name.dropFirst(remotes.count)), oid: $0.oid, isRemote: true) }
            .sorted { $0.name < $1.name }
        return result
    }

    /// oid -> owning tip. Each tip, in `tips` order, claims its first-parent
    /// chain within `rows` until it reaches a commit already claimed. A commit
    /// no tip's first-parent chain reaches (history merged in from a deleted
    /// branch) has no owner.
    public static func owners(in rows: [GraphRow], tips: [BranchTip]) -> [String: BranchTip] {
        let byOid = Dictionary(rows.map { ($0.oid, $0) }, uniquingKeysWith: { first, _ in first })
        var owners: [String: BranchTip] = [:]
        for tip in tips {
            var next: String? = tip.oid
            while let oid = next, let row = byOid[oid], owners[oid] == nil {
                owners[oid] = tip
                next = row.parents.first
            }
        }
        return owners
    }

    /// The branch an edge is drawn for. A first-parent edge belongs to its
    /// child's branch. Any other parent edge -- the line a merge draws to the
    /// history it merged -- belongs to the branch owning that parent, falling
    /// back to the child's. Both rows the edge spans compute the same answer.
    public static func owner(of edge: LaneEdge, in owners: [String: BranchTip]) -> BranchTip? {
        edge.parentIndex == 0 ? owners[edge.child] : (owners[edge.parent] ?? owners[edge.child])
    }
}

public nonisolated enum BranchColor {
    /// #0639: the lane colours, each with an explicit light and dark value
    /// that stands at least 3:1 against the window background (WCAG 1.4.11,
    /// non-text contrast) -- measured: light 4.29-5.17, dark 4.59-9.37. The
    /// order and hues are #0366's system palette (blue, orange, green,
    /// purple, pink, teal, indigo, red, mint, brown), so every branch keeps
    /// its colour; the light values are darkened where the system colour
    /// fell under 3:1 on white (orange 2.31, green 2.22, teal 2.16, mint 2.12).
    public static let entries: [PaletteColor] = [
        PaletteColor(light: 0x0071E3, dark: 0x0A91FF), // blue
        PaletteColor(light: 0xC25E00, dark: 0xFF9230), // orange
        PaletteColor(light: 0x1E8A3C, dark: 0x30D158), // green
        PaletteColor(light: 0xB02FC9, dark: 0xDB34F2), // purple
        PaletteColor(light: 0xD91A4A, dark: 0xFF375F), // pink
        PaletteColor(light: 0x00808F, dark: 0x00D2E0), // teal
        PaletteColor(light: 0x5E55F5, dark: 0x6D7CFF), // indigo
        PaletteColor(light: 0xD9252B, dark: 0xFF4245), // red
        PaletteColor(light: 0x00857A, dark: 0x00DAC3), // mint
        PaletteColor(light: 0x8F6440, dark: 0xB78A66), // brown
    ]

    /// `entries` as SwiftUI colours, in the same order -- what lanes,
    /// chips and label underlines draw with.
    public static let palette: [Color] = entries.map(\.color)

    /// FNV-1a (64-bit) over the key's UTF-8 bytes, reduced into `palette`.
    /// Deliberately not `hashValue`: Swift seeds `Hasher` per process, so a
    /// `hashValue`-based colour would change on every launch.
    public static func index(forKey key: String) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return Int(hash % UInt64(palette.count))
    }

    /// #0611: the branch map's lane colours, left to right. Each lane keeps
    /// its branch's own index (`natural`, from `index(forKey:)`) unless the
    /// lane to its left drew that index; then it takes the next index round
    /// the palette. So adjacent lanes never share a colour, and a branch
    /// changes colour only while it sits beside a branch hashed to the same
    /// one. A `nil` lane (grey, or a colour outside the palette) keeps `nil`
    /// and constrains nothing.
    public static func laneIndices(_ natural: [Int?]) -> [Int?] {
        var result: [Int?] = []
        result.reserveCapacity(natural.count)
        for index in natural {
            guard let index else {
                result.append(nil)
                continue
            }
            let left = result.last ?? nil
            result.append(left == index ? (index + 1) % palette.count : index)
        }
        return result
    }

    /// `nil` -- history no branch owns -- draws in `.secondary`.
    public static func color(for tip: BranchTip?) -> Color {
        guard let tip else { return .secondary }
        return palette[index(forKey: tip.colorKey)]
    }
}
