#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

private let looseDistance: CGFloat = 60
private let clearanceFromStrangers: CGFloat = 60
private let clearanceFromMates: CGFloat = 10
private let clearanceFromClick: CGFloat = 40
/// Width over height of the area that should fit in the window.
private let preferredShape: CGFloat = 1.6

extension Desk {
    /// Where a new terminal appears: at the clicked point when it is free, otherwise beside what already exists.
    public func frameForNewPane(size: CGSize, in groupID: UUID?, near point: CGPoint?) -> CGRect {
        if groupID == nil, let point {
            let clicked = CGRect(origin: CGPoint(x: snapped(point.x), y: snapped(point.y)), size: size)
            if panes.allSatisfy({ !$0.frame.isNear(clicked, within: clearanceFromClick) }) { return clicked }
        }
        return freeFrame(size: size, beside: groupID == nil ? panes : panes(in: groupID), in: groupID, ignoring: nil)
    }

    /// Free spot beside one of the `anchors` that keeps them all closest to the shape of a window.
    /// Right and below come first, so the desk grows in reading order.
    func freeFrame(size: CGSize, beside anchors: [Pane], in groupID: UUID?, ignoring ignoredID: UUID?) -> CGRect {
        let others = panes.filter { $0.id != ignoredID }
        guard let everything = boundingBox(others.map(\.frame)) else { return CGRect(origin: .zero, size: size) }
        let neighbors = anchors.filter { $0.id != ignoredID }.map(\.frame)
        let area = boundingBox(neighbors) ?? everything
        let distance = groupID == nil ? looseDistance : DeskMetrics.groupPadding
        let sides = [area] + neighbors
        let ahead = sides.flatMap { side in
            [CGPoint(x: side.maxX + distance, y: side.minY), CGPoint(x: side.minX, y: side.maxY + distance)]
        }
        let behind = sides.flatMap { side in
            [CGPoint(x: side.minX - size.width - distance, y: side.minY),
             CGPoint(x: side.minX, y: side.minY - size.height - distance)]
        }
        func best(of origins: [CGPoint]) -> CGRect? {
            origins.map { CGRect(origin: $0, size: size) }
                .filter { isFree($0, among: others, in: groupID) }
                .min { (spread(area.union($0)), $0.minY, $0.minX) < (spread(area.union($1)), $1.minY, $1.minX) }
        }
        let fallback = groupID == nil
            ? CGPoint(x: everything.minX, y: everything.maxY + looseDistance)
            : CGPoint(x: area.minX, y: area.maxY + distance)
        return best(of: ahead) ?? best(of: behind) ?? CGRect(origin: fallback, size: size)
    }

    private func isFree(_ frame: CGRect, among others: [Pane], in groupID: UUID?) -> Bool {
        others.allSatisfy { other in
            let isMate = groupID != nil && other.groupID == groupID
            return !other.frame.isNear(frame, within: isMate ? clearanceFromMates : clearanceFromStrangers)
        }
    }

    /// Height of the window needed to see the whole area.
    private func spread(_ area: CGRect) -> CGFloat {
        max(area.width / preferredShape, area.height)
    }
}
