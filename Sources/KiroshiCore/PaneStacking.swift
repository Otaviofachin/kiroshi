#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Which terminal is drawn over which, when they are on top of each other.
extension Desk {
    /// Until someone changes the order, the last used is in front.
    public var panesFromBackToFront: [Pane] {
        panes.sorted { ($0.stackOrder ?? 0, $0.lastUsed) < ($1.stackOrder ?? 0, $1.lastUsed) }
    }

    /// Several panes raised together keep the order they had among themselves.
    public mutating func bringToFront(_ paneIDs: [UUID]) {
        let order = panesFromBackToFront.map(\.id)
        let raised = order.filter(paneIDs.contains)
        guard order.suffix(raised.count) != raised[...] else { return }
        let front = stackOrders.upperBound
        for (offset, id) in raised.enumerated() { setStackOrder(front + 1 + offset, of: id) }
    }

    public mutating func sendToBack(_ paneID: UUID) {
        setStackOrder(stackOrders.lowerBound - 1, of: paneID)
    }

    /// Whether another pane is drawn over part of this one.
    public func isCovered(_ paneID: UUID) -> Bool {
        overlappingPanes(of: paneID).above
    }

    /// Whether this pane is drawn over part of another.
    public func isCovering(_ paneID: UUID) -> Bool {
        overlappingPanes(of: paneID).below
    }

    private func overlappingPanes(of paneID: UUID) -> (above: Bool, below: Bool) {
        let order = panesFromBackToFront
        guard let position = order.firstIndex(where: { $0.id == paneID }) else { return (false, false) }
        let overlaps = { (other: Pane) in other.frame.isNear(order[position].frame, within: 0) }
        return (order[(position + 1)...].contains(where: overlaps), order[..<position].contains(where: overlaps))
    }

    /// Panes that were never reordered count as zero, so the range always includes it.
    private var stackOrders: ClosedRange<Int> {
        let orders = panes.compactMap(\.stackOrder) + [0]
        return (orders.min() ?? 0)...(orders.max() ?? 0)
    }

    private mutating func setStackOrder(_ order: Int, of paneID: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        panes[index].stackOrder = order
    }
}
