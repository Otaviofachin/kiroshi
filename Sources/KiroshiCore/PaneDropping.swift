#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

extension Desk {
    /// Inside a group, nobody stays under the pane that was just dropped: it keeps its place and whoever is in the way
    /// moves as little as possible. A mate that was right under it goes to the place it left, or as close as it can.
    ///
    /// - Parameter start: the desk before the drag.
    public mutating func makeRoomForDropped(_ id: UUID, since start: Desk) {
        guard let dropped = pane(id), let groupID = dropped.groupID else { return }
        let mates = panes(in: groupID).filter { $0.id != id }
        let earlier = start.pane(id).flatMap { $0.groupID == groupID ? $0.frame : nil }
        guard mates.contains(where: { $0.frame.isNear(dropped.frame, within: 0) }),
              let areaBefore = boundingBox(mates.map(\.frame) + [earlier].compactMap(\.self)) else { return }
        var settled = [dropped.frame]
        var arrivals = [Arrival(from: dropped.frame, to: dropped.frame)]
        for mate in mates.sorted(by: { $0.frame.distance(to: dropped.frame) < $1.frame.distance(to: dropped.frame) }) {
            var frame = mate.frame
            if arrivals.contains(where: { $0.isInTheWay(of: mate.frame) }) {
                var wanted = mate.frame
                if let earlier, dropped.frame.contains(mate.frame.center) { wanted.origin = earlier.origin }
                frame = closestFreeFrame(to: wanted, avoiding: settled)
                arrivals.append(Arrival(from: mate.frame, to: frame))
                setFrame(frame, of: mate.id)
            }
            settled.append(frame)
        }
        guard let area = boundingBox(panes(in: groupID).map(\.frame)) else { return }
        self = makingRoom(around: dropped, from: areaBefore, to: area)
    }

    private mutating func setFrame(_ frame: CGRect, of id: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == id }) else { return }
        panes[index].frame = frame
    }
}

/// A pane in a new place.
private struct Arrival {
    let from: CGRect
    let to: CGRect

    /// Two that were already closer than usual only make room when one ends up over the other.
    func isInTheWay(of frame: CGRect) -> Bool {
        let gap = DeskMetrics.groupPadding
        return to.isNear(frame, within: from.isNear(frame, within: gap) ? 0 : gap)
    }
}

/// Beside the obstacle furthest to the right there is always room, so a free place is always found.
private func closestFreeFrame(to frame: CGRect, avoiding obstacles: [CGRect]) -> CGRect {
    let gap = DeskMetrics.groupPadding
    let isFree = { (candidate: CGRect) in !obstacles.contains { $0.isNear(candidate, within: gap) } }
    if isFree(frame) { return frame }
    let beside = obstacles.flatMap { obstacle in
        [
            CGPoint(x: obstacle.maxX + gap, y: frame.minY),
            CGPoint(x: frame.minX, y: obstacle.maxY + gap),
            CGPoint(x: obstacle.minX - gap - frame.width, y: frame.minY),
            CGPoint(x: frame.minX, y: obstacle.minY - gap - frame.height),
        ]
    }
    return beside.map { CGRect(origin: $0, size: frame.size) }.filter(isFree)
        .min { $0.distance(to: frame) < $1.distance(to: frame) } ?? frame
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }

    /// Between the centers.
    func distance(to other: CGRect) -> CGFloat {
        hypot(midX - other.midX, midY - other.midY)
    }
}
