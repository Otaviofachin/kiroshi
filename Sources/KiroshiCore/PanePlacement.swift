#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

private let clearanceFromStrangers: CGFloat = 60
private let clearanceFromMates: CGFloat = 10
private let clearanceFromClick: CGFloat = 40
/// Two group outlines side by side never touch.
private let clearanceBetweenAreas = DeskMetrics.groupPadding * 2
/// Width over height of the area that should fit in the window.
private let preferredShape: CGFloat = 1.6

extension Desk {
    /// Finds a spot for a pane that is already on the desk. When its group is surrounded, the others make room.
    public mutating func place(_ id: UUID, near point: CGPoint? = nil) {
        guard let index = panes.firstIndex(where: { $0.id == id }) else { return }
        let pane = panes[index]
        var others = self
        others.panes.remove(at: index)
        let frame = others.frameForNewPane(size: pane.frame.size, in: pane.groupID, near: point)
        panes[index].frame = frame
        guard pane.groupID != nil, let area = boundingBox(others.panes(in: pane.groupID).map(\.frame)) else { return }
        if touchesStrangers(area.union(frame), of: pane) {
            self = makingRoom(around: pane, from: area, to: area.union(frame))
        }
    }

    /// At the clicked point when it is free, otherwise beside what already exists.
    func frameForNewPane(size: CGSize, in groupID: UUID?, near point: CGPoint?) -> CGRect {
        guard groupID == nil else { return groupedFrame(size: size, in: groupID) }
        if let point {
            let clicked = CGRect(origin: CGPoint(x: snapped(point.x), y: snapped(point.y)), size: size)
            if !strangers(of: nil).contains(where: { $0.isNear(clicked, within: clearanceFromClick) }) { return clicked }
        }
        return looseFrame(size: size, beside: strangers(of: nil))
    }

    func looseFrame(size: CGSize, beside anchors: [CGRect]) -> CGRect {
        let everyone = strangers(of: nil)
        guard let everything = boundingBox(everyone) else { return CGRect(origin: .zero, size: size) }
        let isFree = { (frame: CGRect) in !everyone.contains { $0.isNear(frame, within: clearanceFromStrangers) } }
        return bestFrame(size: size, beside: anchors, distance: DeskMetrics.groupSpacing, where: isFree)
            ?? bestFrame(size: size, beside: [everything], distance: DeskMetrics.groupSpacing, where: isFree)
            ?? CGRect(origin: .zero, size: size)
    }

    private func groupedFrame(size: CGSize, in groupID: UUID?) -> CGRect {
        let mates = panes(in: groupID).map(\.frame), strangers = strangers(of: groupID)
        guard let area = boundingBox(mates) else { return looseFrame(size: size, beside: strangers) }
        let isClean = { (frame: CGRect) in
            !mates.contains { $0.isNear(frame, within: clearanceFromMates) }
                && !strangers.contains { $0.isNear(frame, within: clearanceFromStrangers) }
                && !strangers.contains { $0.isNear(area.union(frame), within: clearanceBetweenAreas) }
        }
        let distance = CGSize(width: DeskMetrics.groupPadding, height: DeskMetrics.groupPadding)
        return bestFrame(size: size, beside: mates, distance: distance, where: isClean)
            ?? bestFrame(size: size, beside: [area], distance: distance) { _ in true }
            ?? CGRect(origin: area.origin, size: size)
    }

    func touchesStrangers(_ area: CGRect, of pane: Pane) -> Bool {
        strangers(of: pane.groupID, ignoring: pane.id).contains { $0.isNear(area, within: clearanceBetweenAreas) }
    }

    /// Areas of the other groups and of every loose pane.
    private func strangers(of groupID: UUID?, ignoring ignoredID: UUID? = nil) -> [CGRect] {
        let otherGroups = groups.filter { $0.id != groupID }.compactMap { group in
            boundingBox(panes(in: group.id).map(\.frame))
        }
        return otherGroups + panes(in: nil).filter { $0.id != ignoredID }.map(\.frame)
    }
}

/// Spot beside one of the `anchors` that keeps them all closest to the shape of a window.
/// Right and below come first, so the desk grows in reading order.
private func bestFrame(
    size: CGSize,
    beside anchors: [CGRect],
    distance: CGSize,
    where isFree: (CGRect) -> Bool
) -> CGRect? {
    guard let area = boundingBox(anchors) else { return nil }
    let sides = [area] + anchors
    let ahead = sides.flatMap { side in
        [CGPoint(x: side.maxX + distance.width, y: side.minY), CGPoint(x: side.minX, y: side.maxY + distance.height)]
    }
    let behind = sides.flatMap { side in
        [CGPoint(x: side.minX - size.width - distance.width, y: side.minY),
         CGPoint(x: side.minX, y: side.minY - size.height - distance.height)]
    }
    func best(of origins: [CGPoint]) -> CGRect? {
        origins.map { CGRect(origin: $0, size: size) }.filter(isFree)
            .min { (spread(area.union($0)), $0.minY, $0.minX) < (spread(area.union($1)), $1.minY, $1.minX) }
    }
    return best(of: ahead) ?? best(of: behind)
}

/// Height of the window needed to see the whole area.
private func spread(_ area: CGRect) -> CGFloat {
    max(area.width / preferredShape, area.height)
}
