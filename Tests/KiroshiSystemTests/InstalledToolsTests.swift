import XCTest
@testable import KiroshiSystem

final class InstalledToolsTests: XCTestCase {
    func testInstalledToolsIgnoresMissingOnes() async throws {
        let home = try TestHome()
        try home.write("#!/bin/sh\n", to: "bin/claude", executable: true)
        let found = await installedTools(["codex", "claude"], launch: home.launch())
        XCTAssertEqual(found, ["claude"])
    }

    func testToolsAddedToThePathByTheUserAreFound() async throws {
        let home = try TestHome(files: [".zshrc": "echo claude; export PATH=\"$HOME/ferramentas:$PATH\""])
        try home.write("#!/bin/sh\n", to: "ferramentas/codex", executable: true)
        let found = await installedTools(["claude", "codex"], launch: home.launch())
        XCTAssertEqual(found, ["codex"])
    }

    func testInstalledToolsGivesUpOnASlowConfiguration() async throws {
        let home = try TestHome(files: [".zshrc": "sleep 31.7"])
        let start = ContinuousClock.now
        let found = await installedTools(["claude"], launch: home.launch(), limit: .milliseconds(500))
        XCTAssertEqual(found, [])
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(3))
    }

    func testAShellThatDoesNotExistFindsNothing() async throws {
        var launch = try TestHome().launch()
        launch.executable = "/nao/existe"
        let found = await installedTools(["claude"], launch: launch)
        XCTAssertEqual(found, [])
    }
}
