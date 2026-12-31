import Foundation
import KiroshiCore
import KiroshiSystem
import Observation

/// A live terminal on the desk.
@Observable
final class PaneSession {
    /// Erases whatever is typed at the prompt.
    private static let eraseLine = "\u{15}"
    /// Checks in a row that prove the shell has stopped reporting.
    private static let silentLimit = 3

    let paneID: UUID
    let surface: TerminalSurface
    /// Short name of the current folder, shown beside the title.
    private(set) var folderLabel = ""
    private(set) var activity = PaneActivity()
    /// Whether the shell says what it runs. Otherwise the system is asked.
    @ObservationIgnored private(set) var hasIntegration = true
    @ObservationIgnored private var silentChecks = 0
    @ObservationIgnored private(set) var startedAt = Date.distantPast
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var pendingCommand: String?
    /// Nil when the shell cannot bring programs back.
    @ObservationIgnored private(set) var programFile: ProgramFile?
    @ObservationIgnored var programs = ProgramRequests()
    /// Time of the last request of each process.
    @ObservationIgnored private var requestTimes: [pid_t: Int] = [:]
    /// How long a command waits for a shell that never says it is ready.
    @ObservationIgnored private let patience: Duration

    init(paneID: UUID, surface: TerminalSurface, patience: Duration = .seconds(5)) {
        self.paneID = paneID
        self.surface = surface
        self.patience = patience
    }

    var status: PaneStatus { activity.status }
    /// The shell is gone, but the terminal stays on the desk.
    var isPaused: Bool { status == .paused }
    var runningCommand: String? { activity.runningCommand }

    /// Whether the system has something to say that the shell may not.
    var needsChecking: Bool { !isPaused && (!hasIntegration || runningCommand != nil || !programs.owners.isEmpty) }

    var isBusy: Bool { !isPaused && surface.process?.isBusy == true }

    /// - Parameter command: typed as soon as the shell is ready.
    func start(_ launch: ShellLaunch, folder: String, running command: String? = nil, at date: Date) {
        startedAt = date
        hasIntegration = launch.hasIntegration
        programFile = launch.programFile
        pendingCommand = command
        if let command { note(.commandRequested(command), at: date) }
        showFolder(folder)
        surface.start(launch, folder: folder)
        guard launch.hasIntegration else { return becomeReady() }
        Task { [weak self, patience] in
            try? await Task.sleep(for: patience)
            self?.becomeReady()
        }
    }

    /// The shell is waiting for a command.
    func becomeReady() {
        guard !isPaused else { return }
        isReady = true
        guard let command = pendingCommand else { return }
        pendingCommand = nil
        surface.send(command + "\r")
    }

    func run(_ command: String, at date: Date) {
        note(.commandRequested(command), at: date)
        guard isReady else { return pendingCommand = command }
        surface.send(Self.eraseLine + command + "\r")
    }

    func note(_ event: PaneEvent, at date: Date) {
        var changed = activity
        changed.handle(event, at: date)
        if changed != activity { activity = changed }
    }

    /// Asked at every check. A shell replaced by another one never says that its command is over, while the system
    /// sees it waiting. True when that has just been proved; from then on the system is asked.
    func noticeSilence() -> Bool {
        guard hasIntegration, isReady, surface.process != nil else { return false }
        silentChecks = runningCommand != nil && !isBusy ? silentChecks + 1 : 0
        guard silentChecks == Self.silentLimit else { return false }
        hasIntegration = false
        return true
    }

    func noteReport() {
        hasIntegration = true
        silentChecks = 0
    }

    /// False when the same process has already said something later.
    func takesTurn(_ report: ResumeReport) -> Bool {
        guard report.time >= requestTimes[report.owner] ?? 0 else { return false }
        requestTimes[report.owner] = report.time
        return true
    }

    func showFolder(_ folder: String) {
        folderLabel = KiroshiCore.folderLabel(
            path: folder,
            home: NSHomeDirectory(),
            repositoryRoot: repositoryRoot(containing: folder)
        )
    }

    /// Nothing that happens from here on is reported. Returns the shell that still has to end.
    func stop() -> EndingShell? {
        guard !isPaused else { return nil }
        surface.onEvent = nil
        pendingCommand = nil
        programFile?.remove()
        note(.paused, at: startedAt)
        let owners = programs.owners.map(\.process)
        programs = ProgramRequests()
        return surface.process?.ending(with: owners)
    }
}
