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

public enum PaneStatus: Equatable, Sendable {
    case idle, running, working, permission, waiting, failed, paused

    public var needsYou: Bool {
        switch self {
        case .permission, .waiting, .failed: true
        case .idle, .running, .working, .paused: false
        }
    }

    public var label: String {
        switch self {
        case .idle: "Parado"
        case .running: "Rodando"
        case .working: "Trabalhando"
        case .permission: "Pede permissão"
        case .waiting: "Esperando você"
        case .failed: "Falhou"
        case .paused: "Pausado"
        }
    }
}

public enum PaneEvent: Equatable, Sendable {
    case signal(TerminalSignal)
    /// Nil when the program stopped reporting its status.
    case agent(AgentState?)
    case bell
    case interruptSent
    /// The app is about to type a command: a shortcut or something to run again.
    case commandRequested(String)
    /// Only from shells that do not report their commands.
    case busy(Bool)
    /// Open means in focus with the app in front.
    case openChanged(Bool)
    case paused
}

/// Turns what a terminal reports into what the user needs to know about it.
public struct PaneActivity: Equatable, Sendable {
    /// A command typed by the user that fails sooner than this was probably seen failing.
    private static let unattendedAfter: TimeInterval = 10
    /// How long a shell may take to open and start what the app typed.
    private static let startsWithin: TimeInterval = 3
    /// Ctrl+C and Ctrl+Z.
    private static let exitCodesOfTheUser = [130, 146]

    private struct Command: Equatable {
        let text: String
        let startedAt: Date
        let isFromApp: Bool
        var wasInterrupted = false
    }

    private var command: Command?
    private var isBusy = false
    private var agent: AgentState?
    private var hasReportedStatus = false
    /// Something that calls the user until the terminal is opened.
    private var call: PaneStatus?
    private var isOpen = false
    private var isPaused = false

    public init() {}

    public var runningCommand: String? { command?.text }
    public var isRunning: Bool { command != nil || isBusy }

    public var status: PaneStatus {
        if isPaused { return .paused }
        if agent == .permission { return .permission }
        if let call { return call }
        if agent == .working { return .working }
        return isRunning && agent == nil ? .running : .idle
    }

    public mutating func handle(_ event: PaneEvent, at date: Date) {
        switch event {
        case .signal(.commandStarted(let text, _)): start(text, at: date, isFromApp: isStartingRequestedCommand)
        case .signal(.commandFinished(let exitCode)): finish(exitCode, at: date)
        case .signal(.attention), .bell: callUser()
        case .signal(.folder), .signal(.ready): break
        case .agent(let state): changeAgent(to: state)
        case .interruptSent: command?.wasInterrupted = true
        case .commandRequested(let text): start(text, at: date, isFromApp: true)
        case .busy(let isBusy): changeBusy(to: isBusy, at: date)
        case .openChanged(let isOpen):
            self.isOpen = isOpen
            if isOpen { call = nil }
        case .paused: stop()
        }
    }

    /// The shell reports the command the app has just typed.
    private var isStartingRequestedCommand: Bool { command?.isFromApp ?? false }

    private mutating func start(_ text: String, at date: Date, isFromApp: Bool) {
        command = Command(text: text, startedAt: date, isFromApp: isFromApp)
        call = nil
    }

    private mutating func finish(_ exitCode: Int, at date: Date) {
        guard let finished = command else { return }
        let isUnattended = finished.isFromApp || date.timeIntervalSince(finished.startedAt) > Self.unattendedAfter
        let wasStoppedByUser = finished.wasInterrupted || Self.exitCodesOfTheUser.contains(exitCode)
        command = nil
        agent = nil
        hasReportedStatus = false
        if exitCode != 0, isUnattended, !wasStoppedByUser, !isOpen { call = .failed }
    }

    private mutating func changeAgent(to state: AgentState?) {
        agent = state
        if state != nil { hasReportedStatus = true }
        switch state {
        case .waiting, .done, .error: call = isOpen ? nil : .waiting
        case .working, .permission: call = nil
        case .idle, nil: break
        }
    }

    /// Whoever reports a status says when it needs the user, so its bells mean something else.
    private mutating func callUser() {
        guard !isOpen, !isPaused, !hasReportedStatus else { return }
        call = .waiting
    }

    private mutating func changeBusy(to isBusy: Bool, at date: Date) {
        let hadTimeToStart = command.map { date.timeIntervalSince($0.startedAt) > Self.startsWithin } ?? false
        if !isBusy, self.isBusy || hadTimeToStart { command = nil }
        self.isBusy = isBusy
    }

    private mutating func stop() {
        let wasOpen = isOpen
        self = PaneActivity()
        isOpen = wasOpen
        isPaused = true
    }
}

public enum ShellExit: Equatable, Sendable {
    case closePane, keepPaused
}

/// Typing `exit` closes the terminal. A shell that dies right away has an error on screen worth reading.
public func shellExit(runningFor duration: TimeInterval) -> ShellExit {
    duration < 2 ? .keepPaused : .closePane
}
