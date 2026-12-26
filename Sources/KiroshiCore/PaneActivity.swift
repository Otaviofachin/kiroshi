import Foundation

/// What a program says about itself through the Program Status Protocol (OSC 7501).
public enum AgentState: Equatable, Sendable {
    case working, permission, waiting, done, idle, error
}

/// With several reports at once, the one that most needs the user wins.
public func mostUrgent(_ states: [AgentState]) -> AgentState? {
    let order: [AgentState] = [.permission, .waiting, .error, .working, .done, .idle]
    return order.first(where: states.contains)
}

public enum ShellExit: Equatable, Sendable {
    case closePane, keepPaused
}

/// Typing `exit` closes the terminal. A shell that dies right away has an error on screen worth reading.
public func shellExit(runningFor duration: TimeInterval) -> ShellExit {
    duration < 2 ? .keepPaused : .closePane
}
