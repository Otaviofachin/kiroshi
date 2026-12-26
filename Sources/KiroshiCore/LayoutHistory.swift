import Foundation

extension Desk {
    /// Position, size, group and name as they were. Terminals opened or closed since then stay that way.
    public func restoringLayout(from earlier: Desk) -> Desk {
        var desk = self
        for index in desk.panes.indices {
            guard let source = earlier.pane(desk.panes[index].id) else { continue }
            desk.panes[index].title = source.title
            desk.panes[index].frame = source.frame
            desk.panes[index].groupID = source.groupID
            desk.panes[index].expansion = source.expansion
        }
        let newer = groups.filter { group in !earlier.groups.contains { $0.id == group.id } }
        desk.groups = earlier.groups + newer
        desk.removeEmptyGroups()
        return desk
    }
}

/// Steps that can be undone, oldest first.
public struct LayoutHistory: Sendable {
    private let limit: Int
    private var steps: [Desk] = []

    public init(limit: Int = 40) {
        self.limit = limit
    }

    public var isEmpty: Bool { steps.isEmpty }

    /// Call before changing the layout.
    public mutating func record(_ desk: Desk) {
        steps = (steps + [desk]).suffix(limit)
    }

    public mutating func undo(_ current: Desk) -> Desk? {
        while let step = steps.popLast() {
            let restored = current.restoringLayout(from: step)
            if restored != current { return restored }
        }
        return nil
    }
}
