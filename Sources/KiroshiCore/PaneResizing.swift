#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

public struct ResizeEdges: OptionSet, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let left = ResizeEdges(rawValue: 1)
    public static let right = ResizeEdges(rawValue: 2)
    public static let top = ResizeEdges(rawValue: 4)
    public static let bottom = ResizeEdges(rawValue: 8)
}

public enum DeskMetrics {
    public static let minimumPaneSize = CGSize(width: 240, height: 150)
    public static let snap: CGFloat = 10
    /// Space between panes of a group, and between them and the group outline.
    public static let groupPadding: CGFloat = 20
    /// Between groups and loose panes. The height leaves room for the group name.
    static let groupSpacing = CGSize(width: 80, height: 110)
    /// An edge this close to a neighbor lines up with it.
    static let attraction: CGFloat = 8
    static let expansionFactor: CGFloat = 1.6
    static let minimumExpandedSize = CGSize(width: 640, height: 420)
}

extension Desk {
    /// Always computed from the desk as it was when the gesture began, so dragging back restores the neighbors.
    public func resizing(_ paneID: UUID, edges: ResizeEdges, by delta: CGSize) -> Desk {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return self }
        let movement = settledMovement(of: panes[index], edges: edges, by: delta)
        guard movement != .zero else { return self }
        var desk = changingFrame(at: index, to: resizedFrame(panes[index].frame, edges: edges, by: movement))
        desk.panes[index].expansion = nil
        return desk
    }

    private func settledMovement(of pane: Pane, edges: ResizeEdges, by delta: CGSize) -> CGSize {
        let neighbors = panes(in: pane.groupID).filter { $0.id != pane.id }.map(\.frame)
        let gap = pane.groupID == nil
            ? DeskMetrics.groupSpacing
            : CGSize(width: DeskMetrics.groupPadding, height: DeskMetrics.groupPadding)
        func settled(_ movement: CGFloat, _ axis: Axis, back: ResizeEdges, front: ResizeEdges, gap: CGFloat) -> CGFloat {
            guard !edges.isDisjoint(with: [back, front]) else { return 0 }
            return settledEdge(of: pane.frame, movedBy: movement, axis, forward: edges.contains(front), among: neighbors, gap: gap)
        }
        return CGSize(
            width: settled(delta.width, .horizontal, back: .left, front: .right, gap: gap.width),
            height: settled(delta.height, .vertical, back: .top, front: .bottom, gap: gap.height)
        )
    }

    /// Enlarges a pane where it is, or puts everything back.
    public mutating func toggleExpansion(_ paneID: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        if let expansion = panes[index].expansion {
            collapse(at: index, expansion)
        } else {
            expand(at: index)
        }
    }

    private mutating func expand(at index: Int) {
        let before = self
        var frame = panes[index].frame
        frame.size = expandedSize(from: frame.size)
        self = changingFrame(at: index, to: frame)
        let moves = zip(before.panes, panes).filter { $0.frame.origin != $1.frame.origin }.map { old, new in
            (old.id, Expansion.Move(from: old.frame.origin, to: new.frame.origin))
        }
        panes[index].expansion = Expansion(
            originalSize: before.panes[index].frame.size,
            moves: Dictionary(uniqueKeysWithValues: moves)
        )
    }

    private mutating func collapse(at index: Int, _ expansion: Expansion) {
        let overlapsBefore = overlapCount
        panes[index].frame.size = expansion.originalSize
        panes[index].expansion = nil
        var restored = self
        for position in restored.panes.indices {
            guard let move = expansion.moves[restored.panes[position].id],
                  restored.panes[position].frame.origin == move.to else { continue }
            restored.panes[position].frame.origin = move.from
        }
        if restored.overlapCount <= overlapsBefore { self = restored }
    }

    private var overlapCount: Int {
        panes.indices.reduce(0) { count, first in
            count + panes[(first + 1)...].filter { $0.frame.isNear(panes[first].frame, within: 0) }.count
        }
    }

    /// Panes of the same group move first; then every other group and loose pane moves as one block.
    private func changingFrame(at index: Int, to frame: CGRect) -> Desk {
        var desk = self
        let pane = panes[index]
        let mates = pane.groupID == nil ? [pane] : panes(in: pane.groupID)
        let oldBounds = boundingBox(mates.map(\.frame)) ?? pane.frame
        desk.panes[index].frame = frame

        var mateBlocks = mates.filter { $0.id != pane.id }.map { Block(frame: $0.frame, paneIDs: [$0.id]) }
        let padding = CGSize(width: DeskMetrics.groupPadding, height: DeskMetrics.groupPadding)
        makeRoom(&mateBlocks, from: pane.frame, to: frame, spacing: padding)
        desk.apply(mateBlocks, movedFrom: self)

        return desk.makingRoom(around: pane, from: oldBounds, to: desk.bounds(of: mates.map(\.id)) ?? frame)
    }

    /// Everyone outside the pane's group moves away from an area that grew.
    func makingRoom(around pane: Pane, from old: CGRect, to new: CGRect) -> Desk {
        var desk = self
        var blocks = otherBlocks(besides: pane)
        makeRoom(&blocks, from: old, to: new, spacing: DeskMetrics.groupSpacing)
        desk.apply(blocks, movedFrom: self)
        return desk
    }

    private func otherBlocks(besides pane: Pane) -> [Block] {
        let groupBlocks = groups.filter { $0.id != pane.groupID }.compactMap { group in
            let members = panes(in: group.id)
            return boundingBox(members.map(\.frame)).map { Block(frame: $0, paneIDs: members.map(\.id)) }
        }
        let looseBlocks = panes(in: nil).filter { $0.id != pane.id }.map { Block(frame: $0.frame, paneIDs: [$0.id]) }
        return groupBlocks + looseBlocks
    }

    private mutating func apply(_ blocks: [Block], movedFrom original: Desk) {
        for block in blocks {
            guard let start = original.bounds(of: block.paneIDs)?.origin, start != block.frame.origin else { continue }
            for index in panes.indices where block.paneIDs.contains(panes[index].id) {
                panes[index].frame.origin.x += block.frame.minX - start.x
                panes[index].frame.origin.y += block.frame.minY - start.y
            }
        }
    }
}

/// Panes that move together when they get out of the way.
private struct Block {
    var frame: CGRect
    let paneIDs: [UUID]
}

private enum Axis {
    case horizontal, vertical

    func start(_ rect: CGRect) -> CGFloat { self == .horizontal ? rect.minX : rect.minY }
    func end(_ rect: CGRect) -> CGFloat { self == .horizontal ? rect.maxX : rect.maxY }
    func length(_ rect: CGRect) -> CGFloat { self == .horizontal ? rect.width : rect.height }
    var crossing: Axis { self == .horizontal ? .vertical : .horizontal }

    /// Whether one would hit the other when moving along this axis.
    func cross(_ rect: CGRect, _ other: CGRect) -> Bool {
        crossing.start(rect) < crossing.end(other) && crossing.end(rect) > crossing.start(other)
    }

    func moving(_ rect: CGRect, to start: CGFloat) -> CGRect {
        var moved = rect
        if self == .horizontal { moved.origin.x = start } else { moved.origin.y = start }
        return moved
    }
}

private func makeRoom(_ blocks: inout [Block], from old: CGRect, to new: CGRect, spacing: CGSize) {
    // Sideways pushes only affect what was beside the old rectangle; what lies below is pushed down instead.
    let beside = CGRect(x: new.minX, y: old.minY, width: new.width, height: old.height)
    if new.maxX > old.maxX { push(&blocks, awayFrom: beside, past: old.maxX, .horizontal, forward: true, gap: spacing.width) }
    if new.minX < old.minX { push(&blocks, awayFrom: beside, past: old.minX, .horizontal, forward: false, gap: spacing.width) }
    if new.maxY > old.maxY { push(&blocks, awayFrom: new, past: old.maxY, .vertical, forward: true, gap: spacing.height) }
    if new.minY < old.minY { push(&blocks, awayFrom: new, past: old.minY, .vertical, forward: false, gap: spacing.height) }
}

private func push(
    _ blocks: inout [Block],
    awayFrom obstacle: CGRect,
    past edge: CGFloat,
    _ axis: Axis,
    forward: Bool,
    gap: CGFloat
) {
    var obstacles = [obstacle]
    let onTheWay = blocks.indices
        .filter { forward ? axis.start(blocks[$0].frame) >= edge - 1 : axis.end(blocks[$0].frame) <= edge + 1 }
        .sorted {
            let (first, second) = (blocks[$0].frame, blocks[$1].frame)
            return forward ? axis.start(first) < axis.start(second) : axis.end(first) > axis.end(second)
        }
    for index in onTheWay {
        let frame = blocks[index].frame
        let blocking = obstacles.filter { axis.cross(frame, $0) }
        let start = blocking.reduce(axis.start(frame)) { position, obstacle in
            forward
                ? max(position, axis.end(obstacle) + gap)
                : min(position, axis.start(obstacle) - gap - axis.length(frame))
        }
        guard start != axis.start(frame) else { continue }
        blocks[index].frame = axis.moving(frame, to: start)
        obstacles.append(blocks[index].frame)
    }
}

/// How far an edge really moves: to where a neighbor ends, to the usual gap from the one it faces, or along the grid.
private func settledEdge(
    of frame: CGRect,
    movedBy movement: CGFloat,
    _ axis: Axis,
    forward: Bool,
    among neighbors: [CGRect],
    gap: CGFloat
) -> CGFloat {
    guard abs(movement) >= DeskMetrics.snap / 2 else { return 0 }
    let edge = forward ? axis.end(frame) : axis.start(frame)
    let wanted = edge + movement
    let aligned = neighbors.map { forward ? axis.end($0) : axis.start($0) }
    let facing = neighbors.filter { axis.cross(frame, $0) }.map { forward ? axis.start($0) - gap : axis.end($0) + gap }
    let closest = (aligned + facing).min { abs($0 - wanted) < abs($1 - wanted) }
    if let closest, abs(closest - wanted) <= DeskMetrics.attraction { return closest - edge }
    return snapped(wanted) - edge
}

private func resizedFrame(_ frame: CGRect, edges: ResizeEdges, by delta: CGSize) -> CGRect {
    var resized = frame
    let minimum = DeskMetrics.minimumPaneSize
    if edges.contains(.right) { resized.size.width = max(minimum.width, frame.width + delta.width) }
    if edges.contains(.left) {
        resized.size.width = max(minimum.width, frame.width - delta.width)
        resized.origin.x = frame.maxX - resized.width
    }
    if edges.contains(.bottom) { resized.size.height = max(minimum.height, frame.height + delta.height) }
    if edges.contains(.top) {
        resized.size.height = max(minimum.height, frame.height - delta.height)
        resized.origin.y = frame.maxY - resized.height
    }
    return resized
}

private func expandedSize(from size: CGSize) -> CGSize {
    CGSize(
        width: max(DeskMetrics.minimumExpandedSize.width, snapped(size.width * DeskMetrics.expansionFactor)),
        height: max(DeskMetrics.minimumExpandedSize.height, snapped(size.height * DeskMetrics.expansionFactor))
    )
}

func snapped(_ value: CGFloat) -> CGFloat {
    (value / DeskMetrics.snap).rounded() * DeskMetrics.snap
}

extension CGRect {
    func isNear(_ other: CGRect, within margin: CGFloat) -> Bool {
        minX < other.maxX + margin && maxX > other.minX - margin && minY < other.maxY + margin && maxY > other.minY - margin
    }
}
