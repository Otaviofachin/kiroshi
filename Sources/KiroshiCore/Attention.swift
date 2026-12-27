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

/// What to tell someone who is not looking at the app, or nil when there is nothing new to say.
/// Never carries what is in the terminal.
public func notificationText(paneTitle: String, groupName: String?, from old: PaneStatus, to new: PaneStatus, isAppActive: Bool) -> String? {
    guard !isAppActive, !old.needsYou, let call = call(for: new) else { return nil }
    return ["\(paneTitle) \(call)", groupName].compactMap(\.self).joined(separator: " · ")
}

private func call(for status: PaneStatus) -> String? {
    switch status {
    case .permission: "pede permissão"
    case .waiting: "está esperando você"
    case .failed: "falhou"
    case .idle, .running, .working, .paused: nil
    }
}
