import Foundation

public func waitingCount(_ statuses: [UUID: PaneStatus]) -> Int {
    statuses.values.filter(\.needsYou).count
}

/// Next terminal that needs the user, in the order of the side list and going around at the end.
public func nextWaiting(in desk: Desk, statuses: [UUID: PaneStatus], after current: UUID?) -> UUID? {
    let order = (desk.groups.map(\.id) + [nil]).flatMap { desk.panes(in: $0) }.map(\.id)
    let start = current.flatMap(order.firstIndex).map { $0 + 1 } ?? 0
    return (order[start...] + order[..<start]).first { statuses[$0]?.needsYou == true }
}
