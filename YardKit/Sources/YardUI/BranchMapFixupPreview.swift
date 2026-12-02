// BranchMapFixupPreview.swift
//
// #0626 (umbrella #0621, guide §11 decision 50): while the pointer is over
// the bubble's Fixup button, the map answers "into which commit?" before the
// click -- a bracket joins the selected commit and its parent, and every
// commit Fixup will copy (and so give a new id) is ringed.
// `BranchMapFixupPreview` says which commits those are and where the marks
// go; it is pure, so `swift test` pins it. `BranchMapFixupPreviewOverlay`
// draws it.

import SwiftUI

public nonisolated enum BranchMapFixupPreview {
    /// What Fixup with Parent on `commit` will rewrite.
    public struct Plan: Equatable, Sendable {
        /// The commit being folded; it disappears.
        public let commit: String
        /// Its parent, rebuilt with `commit`'s tree -- a new id.
        public let parent: String
        /// Every commit `Rewrite.fixup` copies onto the fold: descendants of
        /// `commit` that `HEAD` reaches (`git rev-list --ancestry-path
        /// commit..HEAD`). Each gets a new id.
        public let rewritten: Set<String>

        public init(commit: String, parent: String, rewritten: Set<String>) {
            self.commit = commit
            self.parent = parent
            self.rewritten = rewritten
        }
    }

    /// The plan for folding `commit`, from the loaded commits' parents.
    /// `nil` when `commit` is a root or a merge, or `head` does not reach it
    /// through the loaded commits -- the cases the Commit menu disables.
    public static func plan(
        commit: String, head: String?, parents: (String) -> [String]?
    ) -> Plan? {
        guard let head, let commitParents = parents(commit), commitParents.count == 1 else { return nil }
        // reaches[oid]: whether `oid` has `commit` as an ancestor (or is it).
        // Iterative post-order over `head`'s ancestors; a commit whose
        // parents are not loaded reaches nothing.
        var reaches: [String: Bool] = [commit: true]
        var stack = [head]
        while let oid = stack.last {
            if reaches[oid] != nil {
                stack.removeLast()
                continue
            }
            let ownParents = parents(oid) ?? []
            let pending = ownParents.filter { reaches[$0] == nil }
            if pending.isEmpty {
                reaches[oid] = ownParents.contains { reaches[$0] == true }
                stack.removeLast()
            } else {
                stack.append(contentsOf: pending)
            }
        }
        guard reaches[head] == true else { return nil }
        let rewritten = Set(reaches.compactMap { $0.value && $0.key != commit ? $0.key : nil })
        return Plan(commit: commit, parent: commitParents[0], rewritten: rewritten)
    }

    /// Where the preview's marks go, in the rows area's coordinates
    /// (`BranchMapGeometry.point`).
    public struct Marks: Equatable, Sendable {
        /// The bracket, start to end: from the commit's node left to the
        /// spine, down the spine, and right to the parent's node.
        public let bracket: [CGPoint]
        /// Each rewritten commit on the map, top to bottom.
        public let rings: [Ring]
    }

    /// A rewritten commit's ring: its oid and its node's centre.
    public struct Ring: Equatable, Sendable {
        public let oid: String
        public let center: CGPoint
    }

    /// How far left of the leftmost of the two nodes the bracket's spine
    /// runs, and how far short of each node its arms stop.
    public static let spineInset: CGFloat = 14
    public static let armGap: CGFloat = BranchMapGeometry.nodeRadius + 3
    /// The ring around a rewritten node.
    public static let ringRadius: CGFloat = BranchMapGeometry.nodeRadius + 4

    /// The marks for `plan` on `nodes` (oid → cell). `nil` when the commit
    /// or its parent is not on the map (folded away, or not loaded). A
    /// rewritten commit that is not on the map gets no ring.
    public static func marks(_ plan: Plan, nodes: [String: BranchMapLayout.Point]) -> Marks? {
        guard let commitCell = nodes[plan.commit], let parentCell = nodes[plan.parent] else { return nil }
        let top = BranchMapGeometry.point(commitCell)
        let bottom = BranchMapGeometry.point(parentCell)
        let spine = min(top.x, bottom.x) - spineInset
        let bracket = [
            CGPoint(x: top.x - armGap, y: top.y), CGPoint(x: spine, y: top.y),
            CGPoint(x: spine, y: bottom.y), CGPoint(x: bottom.x - armGap, y: bottom.y),
        ]
        let rings = plan.rewritten.compactMap { oid in nodes[oid].map { (oid, $0) } }
            .sorted { ($0.1.row, $0.1.lane, $0.0) < ($1.1.row, $1.1.lane, $1.0) }
            .map { Ring(oid: $0.0, center: BranchMapGeometry.point($0.1)) }
        return Marks(bracket: bracket, rings: rings)
    }

    /// What VoiceOver (and the VM spike) reads for the bracket.
    public static func bracketLabel(commit: String, parent: String, rewrittenCount: Int) -> String {
        let ids = rewrittenCount == 1 ? "1 commit above gets a new ID" : "\(rewrittenCount) commits above get new IDs"
        return "Fixup preview: “\(commit)” folds into “\(parent)”; \(ids)"
    }
}

/// #0626: the preview's marks over the map. Draws only inside the marks'
/// bounding box, so a preview never sizes a layer to the whole history.
/// `systemOrange` and `systemYellow` are dynamic system colours, so the
/// marks read in Light and Dark. Takes no clicks.
struct BranchMapFixupPreviewOverlay: View {
    let marks: BranchMapFixupPreview.Marks
    /// The bracket's accessibility label.
    let label: String
    /// A ring's accessibility label, from its commit's oid.
    let ringLabel: (String) -> String

    private static let stroke = Color(nsColor: .systemOrange)
    private static let halo = Color(nsColor: .systemYellow).opacity(0.4)

    var body: some View {
        let radius = BranchMapFixupPreview.ringRadius
        let points = marks.bracket + marks.rings.map(\.center)
        let box = CGRect(
            x: (points.map(\.x).min() ?? 0) - radius - 2, y: (points.map(\.y).min() ?? 0) - radius - 2,
            width: 0, height: 0)
        let size = CGSize(
            width: (points.map(\.x).max() ?? 0) + radius + 2 - box.minX,
            height: (points.map(\.y).max() ?? 0) + radius + 2 - box.minY)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.translateBy(x: -box.minX, y: -box.minY)
                var bracket = Path()
                bracket.addLines(marks.bracket)
                context.stroke(
                    bracket, with: .color(Self.stroke),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                for center in marks.rings.map(\.center) {
                    let ring = Path(ellipseIn: CGRect(
                        x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                    context.fill(ring, with: .color(Self.halo))
                    context.stroke(
                        ring, with: .color(Self.stroke), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                }
            }
            .frame(width: size.width, height: size.height)
            .accessibilityHidden(true)
            // One element for the bracket and one per ring, so VoiceOver
            // and the VM spike can read the preview the Canvas draws.
            Color.clear
                .frame(width: size.width, height: size.height)
                .accessibilityElement()
                .accessibilityLabel(label)
                .accessibilityIdentifier("map-fixup-bracket")
            ForEach(marks.rings, id: \.oid) { ring in
                let center = ring.center
                Color.clear
                    .frame(width: radius * 2, height: radius * 2)
                    .accessibilityElement()
                    .accessibilityLabel(ringLabel(ring.oid))
                    .accessibilityIdentifier("map-fixup-rewritten")
                    .offset(x: center.x - radius - box.minX, y: center.y - radius - box.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .offset(x: box.minX, y: box.minY)
        .allowsHitTesting(false)
    }
}
