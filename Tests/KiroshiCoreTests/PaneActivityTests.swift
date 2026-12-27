import XCTest
@testable import KiroshiCore

final class PaneActivityTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1000)
    private var activity = PaneActivity()

    override func setUp() {
        activity = PaneActivity()
    }

    private func send(_ events: PaneEvent..., after seconds: TimeInterval = 0) {
        events.forEach { activity.handle($0, at: start.addingTimeInterval(seconds)) }
    }

    private func runCommand(for seconds: TimeInterval, exitCode: Int) {
        send(.signal(.commandStarted("npm test")))
        send(.signal(.commandFinished(exitCode: exitCode)), after: seconds)
    }

    // MARK: Commands

    func testRunningWhileThereIsACommand() {
        XCTAssertEqual(activity.status, .idle)
        send(.signal(.commandStarted("npm run dev")))
        XCTAssertEqual(activity.status, .running)
        XCTAssertEqual(activity.runningCommand, "npm run dev")
        send(.signal(.commandFinished(exitCode: 0)))
        XCTAssertEqual(activity.status, .idle)
        XCTAssertNil(activity.runningCommand)
    }

    func testLongCommandThatFailsNeedsYou() {
        runCommand(for: 10.1, exitCode: 1)
        XCTAssertEqual(activity.status, .failed)
        XCTAssertTrue(activity.status.needsYou)
    }

    func testQuickFailureIsIgnored() {
        runCommand(for: 9.9, exitCode: 1)
        XCTAssertEqual(activity.status, .idle)
    }

    func testShortcutFailureNeedsYouEvenWhenQuick() {
        send(.commandRequested("npm run dev"))
        XCTAssertEqual(activity.runningCommand, "npm run dev")
        XCTAssertEqual(activity.status, .running)
        send(.signal(.commandStarted("npm run dev")), after: 1)
        send(.signal(.commandFinished(exitCode: 1)), after: 2)
        XCTAssertEqual(activity.status, .failed)
        runCommand(for: 1, exitCode: 1)
        XCTAssertEqual(activity.status, .idle, "o comando seguinte foi digitado pelo usuário")
    }

    func testInterruptedCommandNeverFails() {
        runCommand(for: 60, exitCode: 130)
        XCTAssertEqual(activity.status, .idle)
        runCommand(for: 60, exitCode: 146)
        XCTAssertEqual(activity.status, .idle, "suspenso com Ctrl+Z")
        send(.signal(.commandStarted("npm run dev")), .interruptSent)
        send(.signal(.commandFinished(exitCode: 1)), after: 60)
        XCTAssertEqual(activity.status, .idle)
    }

    func testInterruptOnlyCountsForThatCommand() {
        send(.interruptSent)
        runCommand(for: 60, exitCode: 1)
        XCTAssertEqual(activity.status, .failed)
        send(.signal(.commandStarted("a")), .interruptSent, .signal(.commandFinished(exitCode: 1)))
        runCommand(for: 60, exitCode: 1)
        XCTAssertEqual(activity.status, .failed)
    }

    func testANewCommandForgetsTheFailure() {
        runCommand(for: 60, exitCode: 1)
        send(.signal(.commandStarted("npm test")))
        XCTAssertEqual(activity.status, .running)
    }

    // MARK: Agents

    func testAgentStates() {
        let expected: [(AgentState, PaneStatus)] = [
            (.working, .working), (.permission, .permission), (.waiting, .waiting), (.done, .waiting), (.error, .waiting), (.idle, .idle),
        ]
        for (state, status) in expected {
            activity = PaneActivity()
            send(.signal(.commandStarted("claude")), .agent(state))
            XCTAssertEqual(activity.status, status, "\(state)")
        }
    }

    func testAgentMovingOnClearsTheCall() {
        send(.signal(.commandStarted("claude")), .agent(.done), .agent(.working))
        XCTAssertEqual(activity.status, .working)
        send(.agent(.permission), .agent(.idle))
        XCTAssertEqual(activity.status, .idle)
    }

    func testAnAgentAtRestIsStillWaitingForYou() {
        send(.signal(.commandStarted("claude")), .agent(.done), .agent(.idle))
        XCTAssertEqual(activity.status, .waiting)
    }

    func testClearedAgentGoesBackToTheShellStatus() {
        send(.signal(.commandStarted("claude")), .agent(.working), .agent(nil))
        XCTAssertEqual(activity.status, .running)
    }

    func testAgentStateEndsWithItsCommand() {
        send(.signal(.commandStarted("claude")), .agent(.working), .signal(.commandFinished(exitCode: 0)))
        XCTAssertEqual(activity.status, .idle)
    }

    /// Reports and commands arrive through different queues.
    func testAReportMayArriveBeforeItsCommand() {
        send(.agent(.working), .signal(.commandStarted("claude")))
        XCTAssertEqual(activity.status, .working)
        send(.bell)
        XCTAssertEqual(activity.status, .working)
    }

    /// A program that is killed has its report taken back only after its command ends.
    func testTheNextCommandCanCallAfterAKilledAgent() {
        send(.signal(.commandStarted("claude")), .agent(.working), .signal(.commandFinished(exitCode: 137)), .agent(nil))
        send(.signal(.commandStarted("codex")), .bell)
        XCTAssertEqual(activity.status, .waiting)
    }

    // MARK: Opening

    func testOpeningClearsWaitingAndFailed() {
        send(.signal(.commandStarted("claude")), .agent(.done), .openChanged(true))
        XCTAssertEqual(activity.status, .idle)
        send(.openChanged(false))
        XCTAssertEqual(activity.status, .idle)
        runCommand(for: 60, exitCode: 1)
        send(.openChanged(true))
        XCTAssertEqual(activity.status, .idle)
    }

    func testPermissionStaysUntilAnswered() {
        send(.signal(.commandStarted("claude")), .agent(.permission), .openChanged(true))
        XCTAssertEqual(activity.status, .permission)
        send(.agent(.working))
        XCTAssertEqual(activity.status, .working)
    }

    func testNothingLightsUpWhileThePaneIsOpen() {
        send(.openChanged(true), .signal(.commandStarted("claude")), .agent(.done))
        XCTAssertEqual(activity.status, .idle)
        activity = PaneActivity()
        send(.openChanged(true), .signal(.commandStarted("make")), .bell, .signal(.attention))
        XCTAssertEqual(activity.status, .running)
        runCommand(for: 60, exitCode: 1)
        XCTAssertEqual(activity.status, .idle)
    }

    func testBellCallsYouOnlyFromTheBackground() {
        send(.signal(.commandStarted("codex")), .bell)
        XCTAssertEqual(activity.status, .waiting)
        send(.openChanged(true), .openChanged(false))
        XCTAssertEqual(activity.status, .running)
        send(.signal(.attention))
        XCTAssertEqual(activity.status, .waiting)
    }

    func testBellIsIgnoredWhenTheAgentReportsItsStatus() {
        send(.signal(.commandStarted("claude")), .agent(.working), .bell, .signal(.attention))
        XCTAssertEqual(activity.status, .working)
        send(.agent(nil), .bell)
        XCTAssertEqual(activity.status, .running)
        send(.signal(.commandFinished(exitCode: 0)), .signal(.commandStarted("codex")), .bell)
        XCTAssertEqual(activity.status, .waiting)
    }

    // MARK: Other shells and pausing

    func testShellWithoutIntegration() {
        send(.busy(true))
        XCTAssertEqual(activity.status, .running)
        send(.busy(false))
        XCTAssertEqual(activity.status, .idle)
        send(.commandRequested("npm run dev"), .busy(true), .busy(false))
        XCTAssertEqual(activity.status, .idle)
        XCTAssertNil(activity.runningCommand)
    }

    /// The program may start and end between two checks.
    func testAnIdleShellMeansTheRequestedCommandIsOver() {
        activity.handle(.commandRequested("date"), at: start)
        activity.handle(.busy(false), at: start.addingTimeInterval(1))
        XCTAssertEqual(activity.status, .running, "o shell pode ainda estar abrindo")
        activity.handle(.busy(false), at: start.addingTimeInterval(4))
        XCTAssertEqual(activity.status, .idle)
    }

    func testPaused() {
        send(.signal(.commandStarted("claude")), .agent(.permission), .paused)
        XCTAssertEqual(activity.status, .paused)
        XCTAssertNil(activity.runningCommand)
        send(.bell)
        XCTAssertEqual(activity.status, .paused)
    }

    func testLabels() {
        let labels = [PaneStatus.idle, .running, .working, .permission, .waiting, .failed, .paused].map(\.label)
        XCTAssertEqual(labels, ["Parado", "Rodando", "Trabalhando", "Pede permissão", "Esperando você", "Falhou", "Pausado"])
        XCTAssertEqual([PaneStatus.idle, .running, .working, .paused].filter(\.needsYou), [])
    }
}
