import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class OpeningTests: XCTestCase {
    func testTheFirstOpeningOffersTheInstalledTools() {
        let first = Opening(.empty, home: "/Users/eu")
        XCTAssertEqual(first.desk, Desk(lastFolder: "/Users/eu"))
        XCTAssertTrue(first.isFirst)
        XCTAssertNil(first.notice)
    }

    func testTheShellIntegrationCanBeTurnedOff() throws {
        let name = "kiroshi-\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertTrue(isShellIntegrationEnabled(in: defaults))
        defaults.set(false, forKey: "shellIntegration")
        XCTAssertFalse(isShellIntegrationEnabled(in: defaults))
    }

    func testASavedDeskOpensAsItWas() {
        var desk = Desk(shortcuts: [], lastFolder: "/p")
        desk.theme = .light
        let opening = Opening(.desk(desk), home: "/Users/eu")
        XCTAssertEqual(opening.desk, desk)
        XCTAssertFalse(opening.isFirst, "um atalho removido voltaria a cada abertura")
        XCTAssertNil(opening.notice)
    }

    func testAnUnreadableFileIsSaid() {
        let opening = Opening(.unreadable(savedAs: URL(filePath: "/x/state-corrompido-1.json")), home: "/Users/eu")
        XCTAssertEqual(opening.desk, Desk(lastFolder: "/Users/eu"))
        XCTAssertEqual(opening.notice, "Não consegui ler a mesa salva. Guardei o arquivo antigo em /x/state-corrompido-1.json.")
    }
}

@MainActor
final class DeskAutosaveTests: XCTestCase {
    private var saved: [Desk] = []
    private var failure: Error?
    private var surface = FakeSurface()

    private func makeController() -> DeskController {
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: true)
        return DeskController(desk: Desk(lastFolder: "/p"), launch: { _ in launch }, makeSurface: { [surface] in surface })
    }

    private func makeAutosave(_ controller: DeskController, delay: Duration = .milliseconds(30)) -> DeskAutosave {
        DeskAutosave(controller: controller, delay: delay) { [unowned self] desk in
            if let failure { throw failure }
            saved.append(desk)
        }
    }

    func testCrashStillRemembersWhatWasRunning() async throws {
        let controller = makeController(), autosave = makeAutosave(controller)
        controller.openPane()
        surface.onEvent?(.signal(.commandStarted("npm run dev")))
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(saved.last?.panes.map(\.resume), [.command("npm run dev")])
        withExtendedLifetime(autosave) {}
    }

    func testChangesMadeTogetherAreSavedOnce() async throws {
        let controller = makeController(), autosave = makeAutosave(controller)
        controller.openPane()
        for _ in 0..<5 {
            controller.pan(by: CGSize(width: 3, height: 0))
            try await Task.sleep(for: .milliseconds(1))
        }
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(saved, [controller.desk])
        withExtendedLifetime(autosave) {}
    }

    func testAnEndlessChangeIsStillSaved() async throws {
        let controller = makeController(), autosave = makeAutosave(controller)
        for _ in 0..<40 {
            controller.pan(by: CGSize(width: 3, height: 0))
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertGreaterThan(saved.count, 1)
        withExtendedLifetime(autosave) {}
    }

    func testQuittingSavesRightAwayAndNothingElseAfter() async throws {
        let controller = makeController(), autosave = makeAutosave(controller, delay: .seconds(60))
        controller.openPane()
        autosave.finish()
        XCTAssertEqual(saved, [controller.desk])
        controller.closePane(controller.desk.panes[0].id)
        autosave.finish()
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(saved.count, 1)
    }

    func testAFailureIsSaidOnce() async throws {
        failure = CocoaError(.fileWriteOutOfSpace)
        let controller = makeController(), autosave = makeAutosave(controller)
        controller.pan(by: CGSize(width: 3, height: 0))
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(controller.notice?.text, "Não consegui salvar a mesa. Vou tentar de novo na próxima mudança.")
        controller.dismissNotice()
        controller.pan(by: CGSize(width: 3, height: 0))
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertNil(controller.notice)
        failure = nil
        controller.pan(by: CGSize(width: 3, height: 0))
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(saved.last, controller.desk)
        withExtendedLifetime(autosave) {}
    }
}
