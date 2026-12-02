// BranchMapView.swift
//
// #0413 (umbrella #0410): the History pane's branch map. Every labelled
// lane's tip sits on the top row under a slanted branch label that stays
// pinned while the map scrolls vertically; each branch's own commits run
// down its lane; #0426: each lane's one connector runs to its parent.
// `BranchMapLayout` places the commits and `BranchMapGeometry` turns cells
// into points; this view only draws and routes input.
//
// Rows are drawn by one `Canvas` strip each inside a `LazyVStack`, so a
// 5,000-commit history realises only the strips on screen. Each strip
// draws the edges `BranchMapGeometry.edgesByRow` lists for it -- an edge
// spanning many rows is drawn piecewise by every strip it crosses -- and
// carries one invisible square target per commit on its row. The target is
// what the pointer, the context menu and accessibility see: one static-text
// element per commit whose label is `CommitRowAccessibility.label`, the
// label #0399's History rows spoke, so VoiceOver and the UI tests read the
// same words.

import SwiftUI
import YardGit

struct BranchMapView: View {
    let layout: BranchMapLayout
    let entriesByOid: [String: CommitLogEntry]
    let chipsByOid: [String: [RefChip]]
    let headOid: String?
    /// #0368: commits a local tip reaches; `nil` treats every commit as local.
    let localOids: Set<String>?
    /// #0402: the filter's matches; `nil` when the filter is off.
    let matches: Set<String>?
    let branchName: String?
    let menuStates: ((String) -> [CommitActionState])?
    let perform: ((CommitAction, String) -> Void)?
    let onOpenChanges: ((String) -> Void)?
    /// #0608: whether the selected commit's Quick View covers the map; `nil`
    /// when the caller offers none. The map keeps keyboard focus while it is
    /// open, so ↑/↓ (and ←/→) still move the selection it shows.
    let quickView: Binding<Bool>?
    /// Scrolls the map to centre this commit when it changes.
    let focusRequest: HistoryScrollRequest?
    /// #0427: a click on a "⋯ N" fold, with its `Fold.key`.
    let onExpandFold: (String) -> Void
    /// #0430: lanes whose branches are merged; drawn faint.
    let dimmedLanes: Set<Int>
    @Binding var selection: String?

    @State private var position = ScrollPosition()
    /// #0606: the visible rect, read only by the bubble.
    @State private var scrollTracker = BranchMapScrollTracker()
    /// #0606: Esc hid the bubble; a new selection shows it again.
    @State private var isBubbleDismissed = false
    /// #0608: the map takes focus back when Quick View opens or closes.
    @FocusState private var isFocused: Bool
    /// #0626: what Fixup would rewrite, while the pointer is over the
    /// bubble's enabled Fixup button; `nil` otherwise.
    @State private var fixupPreview: BranchMapFixupPreview.Plan?

    var body: some View {
        let content = BranchMapGeometry.contentSize(layout)
        let edgesByRow = BranchMapGeometry.edgesByRow(layout)
        let nodesByRow = BranchMapGeometry.nodesByRow(layout)
        let foldsByRow = BranchMapGeometry.foldsByRow(layout)
        let nodeRowByOid = Dictionary(
            layout.nodes.map { ($0.oid, $0) }, uniquingKeysWith: { first, _ in first })
        // #0611: computed once per update, not once per stroke.
        let colors = BranchMapLaneStyle.colors(layout)
        let dashed = BranchMapLaneStyle.dashedLanes(layout, localOids: localOids)

        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(0..<layout.rowCount, id: \.self) { row in
                        strip(
                            row: row, width: content.width, edges: edgesByRow[row], nodes: nodesByRow[row],
                            folds: foldsByRow[row], style: LaneStyle(colors: colors, dashed: dashed))
                    }
                } header: {
                    BranchMapHeader(
                        layout: layout, width: content.width, dimmedLanes: dimmedLanes, colors: colors,
                        dashedLanes: dashed)
                }
            }
            .frame(width: content.width, alignment: .leading)
            // #0606: the selected commit's bubble, beside its node. It
            // scrolls with the content. #0615: its buttons take clicks;
            // the rest of the map is not covered by it.
            .overlay(alignment: .topLeading) {
                if let selection, !isBubbleDismissed, let node = nodeRowByOid[selection],
                   let entry = entriesByOid[selection] {
                    let center = BranchMapGeometry.point(node.point)
                    BranchMapBubbleOverlay(
                        content: BranchMapBubbleContent(entry: entry, chips: chipsByOid[selection] ?? []),
                        node: CGPoint(x: center.x, y: center.y + BranchMapGeometry.headerHeight),
                        tracker: scrollTracker,
                        items: bubbleItems(for: selection),
                        onAction: { runBubbleAction($0, on: selection) },
                        onHover: { previewBubbleAction($0, hovering: $1, on: selection) })
                }
            }
            // #0626: the fixup preview -- a bracket from the selected commit
            // to its parent, and a ring on every commit that gets a new id.
            // Drawn only for the selection whose bubble is showing, so a
            // preview left behind by a vanished button draws nothing.
            .overlay(alignment: .topLeading) {
                if let plan = fixupPreview, plan.commit == selection, !isBubbleDismissed,
                   let marks = BranchMapFixupPreview.marks(
                       plan, nodes: nodeRowByOid.mapValues(\.point)) {
                    BranchMapFixupPreviewOverlay(
                        marks: marks,
                        label: BranchMapFixupPreview.bracketLabel(
                            commit: entriesByOid[plan.commit]?.subject ?? plan.commit,
                            parent: entriesByOid[plan.parent]?.subject ?? plan.parent,
                            rewrittenCount: plan.rewritten.count),
                        ringLabel: { "New ID: " + (entriesByOid[$0]?.subject ?? $0) })
                    .padding(.top, BranchMapGeometry.headerHeight)
                }
            }
        }
        // #0611: the legend stays in the corner while the map scrolls.
        .overlay(alignment: .topTrailing) {
            if !dashed.isEmpty {
                BranchMapLegend().padding(.top, 4).padding(.trailing, 16)
            }
        }
        // A 2-D scroll view otherwise opens centred; the map reads from
        // `HEAD`'s lane at the top left (measured in the VM, 2026-09-23).
        .defaultScrollAnchor(.topLeading)
        .scrollPosition($position)
        .onScrollGeometryChange(for: CGRect.self, of: { $0.visibleRect }) { _, rect in
            scrollTracker.scrolledRect = rect
        }
        // #0610 round 2: the visible size from layout, which stays current
        // when the scroll geometry's size does not (see the tracker).
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
            scrollTracker.viewportSize = size
        }
        .onChange(of: selection) { _, _ in
            isBubbleDismissed = false
            fixupPreview = nil
        }
        .onChange(of: focusRequest) { _, request in
            guard let request, let node = nodeRowByOid[request.oid] else { return }
            scroll(to: node, content: content)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        // #0608: Quick View opened by Space or the bubble, or closed by
        // Esc or its Map button -- either way the map holds the keys.
        .onChange(of: quickView?.wrappedValue) { _, _ in
            isFocused = true
        }
        // #0608: Space shows the selected commit's Quick View, and again
        // returns to the map. `.down` only, so holding Space does not flicker.
        .onKeyPress(.space, phases: .down) { press in
            guard let quickView, BranchMapKeys.togglesQuickView(press.modifiers),
                  quickView.wrappedValue || selection != nil
            else { return .ignored }
            quickView.wrappedValue.toggle()
            return .handled
        }
        // #0606: Esc hides the bubble and keeps the selection. #0608: with
        // Quick View open, Esc returns to the map first.
        .onKeyPress(.escape) {
            if let quickView, quickView.wrappedValue {
                quickView.wrappedValue = false
                return .handled
            }
            guard selection != nil, !isBubbleDismissed else { return .ignored }
            isBubbleDismissed = true
            return .handled
        }
        // #0615: F alone fixes up the selected commit, as GitUp does. Only
        // while the map has focus, so typing "f" in a text field never
        // reaches it; `.down` only, so holding F does not fix up twice.
        .onKeyPress(characters: BranchMapKeys.fixupCharacters, phases: .down) { press in
            guard BranchMapKeys.firesFixup(press.modifiers), let selection,
                  bubbleItems(for: selection).contains(where: { $0.kind == .commit(.fixupIntoParent) && $0.isEnabled })
            else { return .ignored }
            fixupPreview = nil
            perform?(.fixupIntoParent, selection)
            return .handled
        }
        // #0377: with a commit selected, Edit ▸ Copy puts its full oid on
        // the pasteboard.
        .copyable(selection.map { [$0] } ?? [])
        // Up and down step through the selected commit's lane. Modified
        // arrows pass through, so the Commit menu's ⌥⌘↑ and ⌥⌘↓ still reach
        // the menu bar (#0383).
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            guard BranchMapKeys.stepsLane(press.modifiers), let selection, let current = nodeRowByOid[selection] else {
                return .ignored
            }
            let step = press.key == .upArrow ? -1 : 1
            // #0426: a lane's rows can skip where a child's commits push
            // its fork point down, so step to the nearest node, not row ± 1.
            let next = step < 0
                ? layout.nodes.last(where: { $0.lane == current.lane && $0.row < current.row })
                : layout.nodes.first(where: { $0.lane == current.lane && $0.row > current.row })
            guard let next else { return .handled }
            self.selection = next.oid
            scroll(to: next, content: content)
            return .handled
        }
        // #0607: left and right move to the nearest commit, by row, in the
        // next lane on that side; at the edge nothing happens. Modified
        // arrows pass through to the menu bar, as above.
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            guard BranchMapKeys.stepsLane(press.modifiers), let selection, let current = nodeRowByOid[selection] else {
                return .ignored
            }
            let step = press.key == .leftArrow ? -1 : 1
            guard let next = BranchMapNavigation.neighbour(of: current, step: step, in: layout.nodes) else {
                return .handled
            }
            self.selection = next.oid
            scroll(to: next, content: content)
            return .handled
        }
    }

    /// #0615: the bubble's buttons for `oid`, from the same rules the
    /// Commit menu renders. None when the map was given no actions.
    private func bubbleItems(for oid: String) -> [BranchMapBubbleActions.Item] {
        guard let menuStates, perform != nil else { return [] }
        return BranchMapBubbleActions.items(menuStates(oid), quickView: quickView != nil)
    }

    private func runBubbleAction(_ kind: BranchMapBubbleActions.Kind, on oid: String) {
        // #0626: the commits the preview names are about to be replaced.
        fixupPreview = nil
        switch kind {
        case .commit(let action): perform?(action, oid)
        case .quickView: quickView?.wrappedValue = true
        }
    }

    /// #0626: the pointer over the bubble's Fixup button previews the fold;
    /// leaving it, or a disabled Fixup, clears the preview.
    private func previewBubbleAction(_ kind: BranchMapBubbleActions.Kind, hovering: Bool, on oid: String) {
        guard kind == .commit(.fixupIntoParent) else { return }
        guard hovering, bubbleItems(for: oid).contains(where: { $0.kind == kind && $0.isEnabled }) else {
            fixupPreview = nil
            return
        }
        fixupPreview = BranchMapFixupPreview.plan(
            commit: oid, head: headOid, parents: { entriesByOid[$0]?.parents })
    }

    private func scroll(to node: BranchMapLayout.Node, content: CGSize) {
        // #0607: the viewport size from layout, as the bubble uses; #0610
        // round 2 found the scroll geometry's size first reported at zero
        // height and never re-reported.
        let offset = BranchMapGeometry.scrollOffset(
            centering: BranchMapGeometry.point(node.point), viewport: scrollTracker.viewportSize,
            content: content)
        withAnimation { position.scrollTo(point: offset) }
    }

    private func strip(
        row: Int, width: CGFloat, edges: [Int], nodes: [Int], folds: [Int], style: LaneStyle
    ) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.translateBy(x: 0, y: -CGFloat(row) * BranchMapGeometry.rowHeight)
                for index in edges {
                    draw(edge: layout.edges[index], in: context, style: style)
                }
                if row == 0 {
                    for header in layout.headers where header.isStub {
                        drawStubMarker(header, in: context, style: style)
                    }
                }
                for index in nodes {
                    draw(node: layout.nodes[index], in: context, style: style)
                }
            }
            .frame(width: width, height: BranchMapGeometry.rowHeight)
            .accessibilityHidden(true)
            ForEach(nodes, id: \.self) { index in
                nodeTarget(layout.nodes[index])
            }
            ForEach(folds, id: \.self) { index in
                foldTarget(layout.folds[index], style: style)
            }
        }
        .frame(width: width, height: BranchMapGeometry.rowHeight, alignment: .topLeading)
    }

    // MARK: Drawing

    /// #0430: a merged lane's opacity -- faint, but still readable.
    static let mergedOpacity: Double = 0.35

    /// #0611: each lane's colour (`BranchMapLaneStyle.colors` -- #0429's
    /// context lanes grey, adjacent lanes never alike) and the remote-only
    /// lanes, computed once per update and handed to every strip.
    struct LaneStyle {
        let colors: [Color]
        let dashed: Set<Int>

        func color(_ lane: Int) -> Color { lane < colors.count ? colors[lane] : .secondary }
    }

    private func draw(edge: BranchMapLayout.Edge, in context: GraphicsContext, style: LaneStyle) {
        var context = context
        if dimmedLanes.contains(edge.from.lane) { context.opacity = Self.mergedOpacity }
        let points = BranchMapGeometry.polyline(edge)
        var path = Path()
        path.addLines(points)
        let color = style.color(edge.from.lane)
        // #0368, re-keyed by #0426: a remote-only lane draws dashed, its
        // vertical and its connector.
        let dashed = style.dashed.contains(edge.from.lane)
        context.stroke(
            path, with: .color(color),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: dashed ? [4, 3] : []))
    }

    private func drawStubMarker(_ header: BranchMapLayout.Header, in context: GraphicsContext, style: LaneStyle) {
        let center = BranchMapGeometry.point(BranchMapLayout.Point(lane: header.lane, row: 0))
        let radius: CGFloat = 3.5
        var context = context
        if dimmedLanes.contains(header.lane) { context.opacity = Self.mergedOpacity }
        let ring = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                          width: radius * 2, height: radius * 2))
        context.fill(ring, with: .color(style.color(header.lane)))
    }

    private func draw(node: BranchMapLayout.Node, in context: GraphicsContext, style: LaneStyle) {
        var context = context
        if let matches, !matches.contains(node.oid) {
            context.opacity = 0.25
        } else if let localOids, !localOids.contains(node.oid) {
            context.opacity = 0.6
        }
        if dimmedLanes.contains(node.lane) { context.opacity *= Self.mergedOpacity }
        let center = BranchMapGeometry.point(node.point)
        let radius = BranchMapGeometry.nodeRadius
        let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                         width: radius * 2, height: radius * 2))
        let color = style.color(node.lane)
        if (entriesByOid[node.oid]?.parents.count ?? 0) > 1 {
            var clearing = context
            clearing.blendMode = .clear
            // #0640: `.clear` erases whatever the shading is, so name no colour.
            clearing.fill(dot, with: .foreground)
            context.stroke(dot, with: .color(color), lineWidth: 2)
        } else {
            context.fill(dot, with: .color(color))
        }
        if node.oid == headOid {
            let ring = radius + 3
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)),
                with: .color(.primary), lineWidth: 1.5)
        }
        if node.oid == selection {
            let ring = radius + 5.5
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)),
                with: .color(.accentColor), lineWidth: 2.5)
        }
    }

    // MARK: Targets

    private func nodeTarget(_ node: BranchMapLayout.Node) -> some View {
        let oid = node.oid
        let side = BranchMapGeometry.nodeTarget
        let label = entriesByOid[oid].map {
            CommitRowAccessibility.label(entry: $0, chips: chipsByOid[oid] ?? [])
        } ?? oid
        return Rectangle()
            .fill(Color.clear)
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                selection = oid
                onOpenChanges?(oid)
            }
            .onTapGesture {
                selection = oid
            }
            .contextMenu {
                BranchMapNodeMenu(
                    oid: oid, branchName: branchName, menuStates: menuStates, perform: perform)
            }
            .help(entriesByOid[oid]?.subject ?? oid)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(selection == oid ? [.isStaticText, .isSelected] : .isStaticText)
            // The tap gestures make the target a Button to accessibility
            // (measured in the VM); a static text keeps #0399's element
            // type, which `historyRows(containing:)` queries.
            .accessibilityRemoveTraits(.isButton)
            .accessibilityAction { selection = oid }
            .padding(.leading, BranchMapGeometry.x(lane: node.lane) - side / 2)
            .padding(.top, (BranchMapGeometry.rowHeight - side) / 2)
    }
}

extension BranchMapView {
    /// #0427: a "⋯ N" capsule over the lane's line; a click opens the fold.
    /// One button-like accessibility element, "Folded N commits".
    fileprivate func foldTarget(_ fold: BranchMapLayout.Fold, style: LaneStyle) -> some View {
        let key = fold.key
        return Text("⋯ \(fold.count)")
            .font(.caption2.monospacedDigit())
            .padding(.horizontal, 5)
            .frame(height: 16)
            .background(Capsule().fill(.background))
            .overlay(Capsule().strokeBorder(style.color(fold.lane), lineWidth: 1.5))
            .fixedSize()
            .opacity(dimmedLanes.contains(fold.lane) ? Self.mergedOpacity : 1)
            .contentShape(Capsule())
            .onTapGesture { onExpandFold(key) }
            .help("\(fold.count) commits folded. Click to show them.")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Folded \(fold.count) commits")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onExpandFold(key) }
            .position(x: BranchMapGeometry.x(lane: fold.lane), y: BranchMapGeometry.rowHeight / 2)
    }
}

/// #0359's context menu for one commit: Copy Commit ID, then the same
/// `CommitActionMenuItems` the menu bar's Commit menu renders. A view of
/// its own so `menuStates` runs when the menu is built, not for every
/// commit on every redraw.
private struct BranchMapNodeMenu: View {
    let oid: String
    let branchName: String?
    let menuStates: ((String) -> [CommitActionState])?
    let perform: ((CommitAction, String) -> Void)?

    var body: some View {
        Button("Copy Commit ID") {
            CommitIDPasteboard.copy(oid)
        }
        if let menuStates, let perform {
            Divider()
            CommitActionMenuItems(
                states: menuStates(oid), branchName: branchName,
                perform: { perform($0, oid) })
        }
    }
}

/// #0557: which arrow presses step the map's selection through its lane.
public nonisolated enum BranchMapKeys {
    /// True for an arrow with no ⌘, ⌥, ⌃ or ⇧. An arrow key always carries
    /// `.function` (measured in the VM: a plain ↓ arrives with rawValue 64),
    /// so `modifiers.isEmpty` never held and ↓/↑ did nothing (#0426, #0557).
    public static func stepsLane(_ modifiers: EventModifiers) -> Bool {
        modifiers.isDisjoint(with: [.command, .option, .control, .shift])
    }

    /// #0615: the keys that fix up the selected commit -- "F" too, so Caps
    /// Lock does not turn the shortcut off.
    public static let fixupCharacters = CharacterSet(charactersIn: "fF")

    /// #0615: F fixes up only with no ⌘, ⌥, ⌃ or ⇧. ⌥⌘F is the Commit
    /// menu's own key equivalent and ⇧F is not a shortcut.
    public static func firesFixup(_ modifiers: EventModifiers) -> Bool {
        modifiers.isDisjoint(with: [.command, .option, .control, .shift])
    }

    /// #0608: Space opens and closes Quick View only with no ⌘, ⌥, ⌃ or ⇧,
    /// so ⌃Space (input sources) and ⌘Space (Spotlight) are never taken.
    public static func togglesQuickView(_ modifiers: EventModifiers) -> Bool {
        modifiers.isDisjoint(with: [.command, .option, .control, .shift])
    }
}

public nonisolated enum BranchMapLabels {
    /// #0611: one ref as a lane label prints it -- `leading` and `trailing`
    /// in the secondary colour around `name`.
    public struct Part: Equatable, Sendable {
        public let leading: String
        public let name: String
        public let trailing: String

        public init(leading: String = "", name: String, trailing: String = "") {
            self.leading = leading
            self.name = name
            self.trailing = trailing
        }

        public var text: String { leading + name + trailing }
    }

    /// #0611: a lane label's parts, each ref name once. A remote-tracking
    /// branch whose branch is a local branch on the same lane (#0426's
    /// fold: `origin/main` at or behind `main`) adds only its remote to that
    /// branch's part -- "main · origin". Any other remote-tracking branch
    /// prints whole, its remote dimmed: "origin/" + "issue/0806". The first
    /// `limit` parts print; `more` counts the rest (#0409: fold, never
    /// truncate a name).
    public static func parts(_ chips: [RefChip], limit: Int = 2) -> (parts: [Part], more: Int) {
        let locals = Set(chips.filter { $0.kind == .localBranch }.map(\.name))
        var remotesOf: [String: [String]] = [:]
        var all: [(name: String, leading: String)] = []
        for chip in chips {
            if chip.kind == .remoteBranch, let slash = chip.name.firstIndex(of: "/") {
                let remote = String(chip.name[..<slash])
                let branch = String(chip.name[chip.name.index(after: slash)...])
                if locals.contains(branch) {
                    remotesOf[branch, default: []].append(remote)
                } else {
                    all.append((branch, remote + "/"))
                }
            } else {
                all.append((chip.name, ""))
            }
        }
        let parts = all.map { entry in
            Part(leading: entry.leading, name: entry.name,
                 trailing: entry.leading.isEmpty
                    ? remotesOf[entry.name].map { " · " + $0.joined(separator: ", ") } ?? "" : "")
        }
        return (Array(parts.prefix(limit)), max(parts.count - limit, 0))
    }

    /// A lane label's text: its parts, then "+N" for the rest.
    public static func title(_ chips: [RefChip], limit: Int = 2) -> String {
        let (parts, more) = parts(chips, limit: limit)
        let names = parts.map(\.text).joined(separator: ", ")
        return more > 0 ? "\(names) +\(more)" : names
    }

    /// What VoiceOver says for a lane label -- every name, and never just a
    /// bare name, so a UI test's exact-name query for a sidebar row cannot
    /// match a lane label instead.
    /// #0430: a merged lane ends in " (merged)".
    public static func accessibilityLabel(_ chips: [RefChip], isMerged: Bool = false) -> String {
        "Lane " + chips.map(\.name).joined(separator: ", ") + (isMerged ? " (merged)" : "")
    }
}
