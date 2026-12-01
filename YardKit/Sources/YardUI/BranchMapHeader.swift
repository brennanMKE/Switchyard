// BranchMapHeader.swift
//
// #0611 (umbrella #0605, guide §11 decision 50): the map's pinned header.
// Each lane's label is horizontal, on its own line of a staircase that
// descends left to right, with a leader in the lane's colour from the label
// down to the lane's tip -- so no leader crosses a label to its left. Each
// ref name is printed once: a remote-tracking branch folded into its local
// namesake prints only its remote ("main · origin"). Adjacent lanes never
// share a colour (`BranchColor.laneIndices`), and a legend says what a
// dashed line means.

import SwiftUI
import YardGit

/// Where a lane's label sits in the pinned header. Pure, so `swift test`
/// pins it.
public nonisolated enum BranchMapLabelLayout {
    /// One label line.
    public static let lineHeight: CGFloat = 14
    /// Lines in the header: `(headerHeight - topInset * 2) / lineHeight`.
    public static let lineCount = 8
    /// Above the top line (and the room left under the bottom one).
    public static let topInset: CGFloat = 4
    /// From the lane's leader to its label's leading edge (its 2-pt
    /// background plate starts here).
    public static let gap: CGFloat = 4
    /// The widest a label draws; a longer one is truncated in the middle
    /// (the tooltip and VoiceOver keep every name). Labels `lineCount` lanes
    /// apart share a line, so this keeps them clear of each other.
    public static let maxWidth: CGFloat = 220

    /// The line (0 is the top) lane `lane`'s label sits on, when the map
    /// has `laneCount` lanes: a staircase descending left to right that ends
    /// on the bottom line, one lane per line. Past `lineCount` lanes it
    /// starts again at the top, and a wrapped lane's leader passes behind
    /// the labels below it.
    public static func line(lane: Int, laneCount: Int) -> Int {
        lineCount - min(max(laneCount, 1), lineCount) + lane % lineCount
    }

    /// The top of `line`, from the header's top.
    public static func y(line: Int) -> CGFloat {
        topInset + CGFloat(line) * lineHeight
    }
}

/// #0611: how each lane of the map is drawn -- its colour, and whether it
/// is dashed.
public nonisolated enum BranchMapLaneStyle {
    /// #0368, re-keyed by #0426: lanes whose tip no local branch reaches
    /// (remote-only lanes) draw dashed. `nil` `localOids` treats every
    /// commit as local, so nothing is dashed.
    public static func dashedLanes(_ layout: BranchMapLayout, localOids: Set<String>?) -> Set<Int> {
        guard let localOids else { return [] }
        return Set(layout.headers.filter { !localOids.contains($0.tipOid) }.map(\.lane))
    }

    /// The palette index a lane's branch names before its neighbours are
    /// considered -- the index `BranchColor.color(for: RefChip)` draws a
    /// chip in. `nil` for a lane drawn grey (#0429's context lanes), or in
    /// a colour outside the palette (a detached `HEAD`, a tag).
    public static func naturalIndex(_ header: BranchMapLayout.Header) -> Int? {
        guard !header.isContext, let chip = header.chips.first else { return nil }
        switch chip.kind {
        case .localBranch: return BranchColor.index(forKey: chip.name)
        case .remoteBranch:
            return BranchColor.index(forKey: BranchTip(name: chip.name, oid: "", isRemote: true).colorKey)
        case .tag, .detachedHead: return nil
        }
    }

    /// Palette indices by lane, `laneCount` long: adjacent lanes never share
    /// one (`BranchColor.laneIndices`). `nil` where `naturalIndex` is `nil`
    /// or the lane has no header.
    public static func indices(_ layout: BranchMapLayout) -> [Int?] {
        var natural = [Int?](repeating: nil, count: max(layout.laneCount, 0))
        for header in layout.headers where header.lane < natural.count {
            natural[header.lane] = naturalIndex(header)
        }
        return BranchColor.laneIndices(natural)
    }

    /// The colour every edge, node, fold and leader of a lane draws in.
    public static func colors(_ layout: BranchMapLayout) -> [Color] {
        let indices = indices(layout)
        var result = [Color](repeating: .secondary, count: indices.count)
        for header in layout.headers where header.lane < result.count {
            if header.isContext {
                result[header.lane] = .gray
            } else if let index = indices[header.lane] {
                result[header.lane] = BranchColor.palette[index]
            } else if let chip = header.chips.first {
                result[header.lane] = BranchColor.color(for: chip)
            }
        }
        return result
    }
}

/// The pinned row of lane labels: one horizontal label per lane, each on
/// its own line, with a leader down to its lane.
struct BranchMapHeader: View {
    let layout: BranchMapLayout
    let width: CGFloat
    let dimmedLanes: Set<Int>
    /// By lane, from `BranchMapLaneStyle.colors`.
    let colors: [Color]
    /// Remote-only lanes, whose leader is dashed like their line.
    let dashedLanes: Set<Int>

    var body: some View {
        let laneCount = layout.laneCount
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                for header in layout.headers {
                    let line = BranchMapLabelLayout.line(lane: header.lane, laneCount: laneCount)
                    let x = BranchMapGeometry.x(lane: header.lane)
                    var path = Path()
                    path.move(to: CGPoint(
                        x: x, y: BranchMapLabelLayout.y(line: line) + BranchMapLabelLayout.lineHeight / 2))
                    path.addLine(to: CGPoint(x: x, y: BranchMapGeometry.headerHeight))
                    var context = context
                    if dimmedLanes.contains(header.lane) { context.opacity = BranchMapView.mergedOpacity }
                    let color = header.lane < colors.count ? colors[header.lane] : .secondary
                    context.stroke(
                        path, with: .color(color),
                        style: StrokeStyle(
                            lineWidth: 1.5, lineCap: .round, dash: dashedLanes.contains(header.lane) ? [4, 3] : []))
                }
            }
            .frame(width: width, height: BranchMapGeometry.headerHeight)
            .accessibilityHidden(true)
            ForEach(layout.headers, id: \.lane) { header in
                BranchMapLabel(header: header, isMerged: dimmedLanes.contains(header.lane))
                    .frame(height: BranchMapLabelLayout.lineHeight)
                    .padding(.leading, BranchMapGeometry.x(lane: header.lane) + BranchMapLabelLayout.gap)
                    .padding(.top, BranchMapLabelLayout.y(
                        line: BranchMapLabelLayout.line(lane: header.lane, laneCount: laneCount)))
            }
        }
        .frame(width: width, height: BranchMapGeometry.headerHeight, alignment: .topLeading)
        .background(.background)
    }
}

private struct BranchMapLabel: View {
    let header: BranchMapLayout.Header
    /// #0430: faint, and "(merged)" to VoiceOver.
    let isMerged: Bool

    var body: some View {
        let isHead = header.chips.first?.isHead == true
        let (parts, more) = BranchMapLabels.parts(header.chips)
        var text = AttributedString()
        for (index, part) in parts.enumerated() {
            if index > 0 { text += AttributedString(", ") }
            text += Self.dim(part.leading)
            text += AttributedString(part.name)
            text += Self.dim(part.trailing)
        }
        if more > 0 { text += Self.dim(" +\(more)") }
        return Text(text)
            .font(.caption.weight(isHead ? .bold : .regular))
            .italic(header.isRemoteOnly)
            .foregroundStyle(header.isContext ? .secondary : .primary)
            .lineLimit(1)
            .truncationMode(.middle)
            // A wrapped lane's leader passes behind this label, not through it.
            .padding(.horizontal, 2)
            .background(.background)
            .frame(maxWidth: BranchMapLabelLayout.maxWidth, alignment: .leading)
            .opacity(isMerged ? 0.45 : 1)
            .help(header.chips.map(\.name).joined(separator: ", ") + (isMerged ? " (merged)" : ""))
            .accessibilityLabel(BranchMapLabels.accessibilityLabel(header.chips, isMerged: isMerged))
    }

    /// Secondary text -- a remote's name, a "+N".
    private static func dim(_ string: String) -> AttributedString {
        var text = AttributedString(string)
        text.foregroundColor = .secondary
        return text
    }
}

/// #0611: what a dashed line means. Shown in the map's top-trailing corner
/// while any lane is remote-only.
struct BranchMapLegend: View {
    var body: some View {
        HStack(spacing: 4) {
            Canvas { context, size in
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(
                    path, with: .color(.secondary), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
            }
            .frame(width: 18, height: 8)
            Text("remote only")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.background, in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(nsColor: .separatorColor)))
        .help("A dashed line is a branch that exists only on a remote: no local branch reaches its tip.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Legend: dashed line, remote only")
        .accessibilityIdentifier("map-legend")
    }
}
