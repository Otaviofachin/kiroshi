#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

public enum GroupChange: Equatable, Sendable {
    case joined(UUID)
    case left(UUID)
}

/// Distances from the other panes of the group.
private let joiningDistance: CGFloat = 20
private let leavingDistance: CGFloat = 40
/// Panes this close are already together.
private let neighborDistance: CGFloat = 120

extension Desk {
    /// Area drawn as the group, around its panes.
    public func outline(of groupID: UUID) -> CGRect? {
        boundingBox(panes(in: groupID).map(\.frame))?
            .insetBy(dx: -DeskMetrics.groupPadding, dy: -DeskMetrics.groupPadding)
    }

    /// The first pane stays where it is and the others come to it.
    public mutating func createGroup(with paneIDs: [UUID], name: String) -> UUID {
        let group = PaneGroup(name: name)
        groups.append(group)
        for id in paneIDs { join(id, group.id) }
        removeEmptyGroups()
        return group.id
    }

    public mutating func movePane(_ id: UUID, to groupID: UUID) {
        guard groups.contains(where: { $0.id == groupID }), pane(id)?.groupID != groupID else { return }
        join(id, groupID)
        removeEmptyGroups()
    }

    public mutating func removeFromGroup(_ id: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == id }), let groupID = panes[index].groupID else { return }
        let mates = panes(in: groupID).filter { $0.id != id }
        panes[index].groupID = nil
        if !mates.isEmpty {
            panes[index].frame = frameOutsideGroups(of: panes[index], beside: mates)
        }
        removeEmptyGroups()
    }

    public mutating func ungroup(_ groupID: UUID) {
        for index in panes.indices where panes[index].groupID == groupID { panes[index].groupID = nil }
        removeEmptyGroups()
    }

    public mutating func duplicatePane(_ id: UUID) -> UUID? {
        guard let original = pane(id) else { return nil }
        let copy = Pane(
            title: original.title,
            folder: original.folder,
            groupID: original.groupID,
            frame: CGRect(origin: .zero, size: original.expansion?.originalSize ?? original.frame.size)
        )
        panes.append(copy)
        place(copy.id)
        return copy.id
    }

    /// Decides the group of a pane that was just dragged.
    public mutating func dropPane(_ id: UUID) -> GroupChange? {
        guard let index = panes.firstIndex(where: { $0.id == id }) else { return nil }
        let frame = panes[index].frame, current = panes[index].groupID
        let mates = panes(in: current).filter { $0.id != id }.map(\.frame)
        if current != nil {
            guard let area = boundingBox(mates),
                  !frame.isNear(area, within: leavingDistance) else { return nil }
        }
        let reached = groups.first { group in
            guard group.id != current, let area = boundingBox(panes(in: group.id).map(\.frame)) else { return false }
            return frame.isNear(area, within: joiningDistance)
        }
        panes[index].groupID = reached?.id
        return reached.map { .joined($0.id) } ?? current.map { .left($0) }
    }

    mutating func removeEmptyGroups() {
        groups.removeAll { group in !panes.contains { $0.groupID == group.id } }
    }

    private mutating func join(_ id: UUID, _ groupID: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == id }) else { return }
        panes[index].groupID = groupID
        if !fitsWhereItIs(panes[index]) { place(id) }
    }

    private func frameOutsideGroups(of pane: Pane, beside mates: [Pane]) -> CGRect {
        var others = self
        others.panes.removeAll { $0.id == pane.id }
        return others.looseFrame(size: pane.frame.size, beside: mates.map(\.frame))
    }

    private func fitsWhereItIs(_ pane: Pane) -> Bool {
        let mates = panes(in: pane.groupID).filter { $0.id != pane.id }.map(\.frame)
        guard let area = boundingBox(mates) else { return true }
        return pane.frame.isNear(area, within: neighborDistance)
            && !mates.contains { $0.isNear(pane.frame, within: 0) }
            && !touchesStrangers(area.union(pane.frame), of: pane)
    }
}
