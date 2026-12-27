import AppKit
import KiroshiCore
import KiroshiSystem
import ObjectiveC
import XCTest
@testable import Kiroshi

@MainActor
final class SwiftTermSurfaceTests: XCTestCase {
    private var events: [SurfaceEvent] = []
    private var scripts: [URL] = []

    override func tearDown() async throws {
        scripts.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    func testDefaultSizeHoldsEightyByTwentyFour() {
        let surface = SwiftTermSurface()
        surface.view.setFrameSize(SwiftTermSurface.size(columns: 80, rows: 24))
        surface.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(surface.terminal.terminalDimensions.cols, 80)
        XCTAssertEqual(surface.terminal.terminalDimensions.rows, 24)
    }

    func testOptionTypesTheKeyboardCharacter() {
        XCTAssertFalse(SwiftTermSurface().terminal.optionAsMetaKey)
    }

    func testEventsArriveInOrder() async throws {
        let surface = try start(printing: #"\033]133;C;kiroshi=t;cmdline_url=ls\a\033]7;file:///tmp?kiroshi=t\a\033]133;D;3;kiroshi=t\a"#)
        try await wait { self.events.contains(.signal(.commandFinished(exitCode: 3))) }
        XCTAssertEqual(events.prefix(3), [.signal(.commandStarted("ls")), .signal(.folder("/tmp")), .signal(.commandFinished(exitCode: 3))])
        withExtendedLifetime(surface) {}
    }

    func testAgentReports() async throws {
        let reports: [(String, AgentState?)] = [
            ("state=working", .working),
            ("state=blocked:kind=permission", .permission),
            ("state=blocked:kind=question", .waiting),
            ("state=blocked", .waiting),
            ("state=done", .done),
            ("state=idle", .idle),
            ("state=error", .error),
            ("state=clear", nil),
        ]
        let output = reports.map { #"\033]7501;\#($0.0)\a"# }.joined(separator: "' ; sleep 0.05; printf '")
        let surface = try start(printing: output)
        try await wait { self.events.contains(.agent(nil)) }
        XCTAssertEqual(events.filter { if case .agent = $0 { true } else { false } }, reports.map { .agent($0.1) })
        withExtendedLifetime(surface) {}
    }

    /// A program that is killed has no time to take its report back.
    func testAReportEndsWithItsCommand() async throws {
        let begin = #"\033]133;C;kiroshi=t;cmdline_url=x\a\033]7501;state=working\a"#, end = #"\033]133;D;137;kiroshi=t\a"#
        let surface = try start(printing: begin + "' ; sleep 0.1; printf '" + end)
        try await wait { self.events.last == .agent(nil) }
        // The library delivers the report and the start of the command in any order.
        XCTAssertTrue(events.prefix(2).contains(.agent(.working)), "\(events)")
        XCTAssertEqual(events.dropFirst(2), [.signal(.commandFinished(exitCode: 137)), .agent(nil)])
        withExtendedLifetime(surface) {}
    }

    func testTheMostUrgentReportWins() {
        XCTAssertEqual(mostUrgent([.working, .permission, .done]), .permission)
        XCTAssertEqual(mostUrgent([.idle, .working]), .working)
        XCTAssertNil(mostUrgent([]))
    }

    func testBellIsReported() async throws {
        let surface = try start(printing: #"\a"#)
        try await wait { self.events.contains(.bell) }
        withExtendedLifetime(surface) {}
    }

    func testExitIsReported() async throws {
        let surface = try start(printing: "fim", exitCode: 4)
        try await wait { self.events.contains(.exited(4)) }
        withExtendedLifetime(surface) {}
    }

    func testLastLineSkipsBlankLines() async throws {
        let surface = try start(printing: #"primeira\r\nsegunda ção\r\n\r\n\r\n"#)
        try await wait { surface.lastLine == "segunda ção" }
    }

    /// Anything printed on the terminal can ask, even a machine reached through `ssh`.
    func testProgramsCannotReadTheClipboard() async throws {
        let clipboard = replaceClipboard()
        clipboard.setString("senha", forType: .string)
        let surface = try start(script: """
            stty -echo; printf '\\033]52;c;?\\a'; IFS= read -r -t 1 -n 5 answer; printf 'resposta=%d.' ${#answer}
            """)
        try await wait { surface.contents.contains("resposta=") }
        XCTAssertTrue(surface.contents.contains("resposta=0."), surface.contents)
    }

    func testProgramsCanStillCopy() async throws {
        let clipboard = replaceClipboard()
        let surface = try start(script: "printf '\\033]52;c;%s\\a' \"$(printf copiado | base64)\"")
        try await wait { clipboard.string(forType: .string) == "copiado" }
        withExtendedLifetime(surface) {}
    }

    func testKeepsThousandsOfLines() async throws {
        let surface = try start(script: "seq 1 5000; echo fim")
        try await wait { surface.lastLine == "fim" }
        XCTAssertTrue(surface.contents.hasPrefix("1\n2\n"), String(surface.contents.prefix(20)))
    }

    func testOnlyControlCIsAnInterruption() {
        XCTAssertTrue(isInterruption(key("c", .control)))
        XCTAssertFalse(isInterruption(key("c", .command)))
        XCTAssertFalse(isInterruption(key("c", [])))
        XCTAssertFalse(isInterruption(key("d", .control)))
    }

    func testControlCIsReportedOnlyByTheFocusedTerminal() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let focused = SwiftTermSurface(), other = SwiftTermSurface()
        [focused, other].forEach { window.contentView?.addSubview($0.view) }
        var focusedEvents: [SurfaceEvent] = [], otherEvents: [SurfaceEvent] = []
        focused.onEvent = { focusedEvents.append($0) }
        other.onEvent = { otherEvents.append($0) }
        window.makeFirstResponder(focused.terminal)
        NSApplication.shared.sendEvent(key("c", .control, in: window))
        XCTAssertEqual(focusedEvents, [.interruptSent])
        XCTAssertEqual(otherEvents, [])
    }

    func testTextKeepsItsSizeWhenTheDeskMovesAfterAZoom() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let desk = try XCTUnwrap(window.contentView), surface = SwiftTermSurface()
        desk.addSubview(surface.view)
        try XCTSkipUnless(surface.terminal.isUsingMetalRenderer)
        let expected = max(1, window.backingScaleFactor * 0.8)
        desk.bounds.size = CGSize(width: 800 / 0.8, height: 600 / 0.8)
        surface.zoom = 0.8
        XCTAssertEqual(try drawnScale(surface), expected, accuracy: 0.001)
        for view in [desk] + surface.terminal.subviews { view.viewDidChangeBackingProperties() }
        surface.terminal.viewDidChangeBackingProperties()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(try drawnScale(surface), expected, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(surface.terminal.metalScaleFactorOverride), expected, accuracy: 0.001)

        // Sometimes only the drawing layer hears about it, long after the terminal did.
        surface.terminal.subviews.forEach { $0.viewDidChangeBackingProperties() }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(try drawnScale(surface), expected, accuracy: 0.001)
    }

    func testReturnReachesTheProgramAndCommandZTypesNothing() async throws {
        NSApplication.shared.mainMenu = makeMainMenu()
        defer { NSApplication.shared.mainMenu = nil }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let surface = SwiftTermSurface()
        window.contentView?.addSubview(surface.view)
        window.makeFirstResponder(surface.terminal)
        let launch = ShellLaunch(executable: "/bin/sh", execName: "sh", environment: ["PATH": "/bin", "PS1": "pronto> "], hasIntegration: false)
        surface.start(launch, folder: "/tmp")
        try await wait { surface.lastLine.contains("pronto>") }
        surface.send("echo feito-$((40 + 2))")
        let enter = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
        )!
        let undo = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6
        )!
        surface.terminal.keyDown(with: undo)
        surface.terminal.keyDown(with: enter)
        try await wait { surface.contents.contains("feito-42\n") }
        await surface.process?.ending().end(gracePeriod: .seconds(1))
    }

    private func drawnScale(_ surface: SwiftTermSurface) throws -> CGFloat {
        let layer = try XCTUnwrap(surface.terminal.subviews.compactMap { $0.layer as? CAMetalLayer }.first)
        XCTAssertEqual(layer.drawableSize.width, layer.bounds.width * layer.contentsScale, accuracy: 1)
        return layer.contentsScale
    }

    private func key(_ character: String, _ modifiers: NSEvent.ModifierFlags, in window: NSWindow? = nil) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window?.windowNumber ?? 0,
            context: nil, characters: character, charactersIgnoringModifiers: character, isARepeat: false, keyCode: 8
        )!
    }

    private func start(printing text: String, exitCode: Int = 0) throws -> SwiftTermSurface {
        try start(script: "sleep 0.1; printf '\(text)'; sleep 0.2; exit \(exitCode)")
    }

    private func start(script contents: String) throws -> SwiftTermSurface {
        let script = FileManager.default.temporaryDirectory.appending(path: "kiroshi-\(UUID().uuidString).sh")
        try "#!/bin/bash\n\(contents)\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        scripts.append(script)
        let surface = SwiftTermSurface()
        surface.view.setFrameSize(SwiftTermSurface.size(columns: 80, rows: 24))
        surface.onEvent = { [weak self] in self?.events.append($0) }
        let environment = ["PATH": "/usr/bin:/bin", "KIROSHI_TOKEN": "t"]
        surface.start(ShellLaunch(executable: script.path, execName: "sh", environment: environment, hasIntegration: true), folder: "/tmp")
        return surface
    }

    /// The user's own clipboard is never touched by a test.
    private func replaceClipboard() -> NSPasteboard {
        NSPasteboard.swapGeneralWithTestClipboard()
        addTeardownBlock { NSPasteboard.swapGeneralWithTestClipboard() }
        clipboardOfTheTest.clearContents()
        return clipboardOfTheTest
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<400 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition(), "\(events)")
    }
}

nonisolated(unsafe) private let clipboardOfTheTest = NSPasteboard.withUniqueName()

private extension NSPasteboard {
    @objc class func testClipboard() -> NSPasteboard { clipboardOfTheTest }

    static func swapGeneralWithTestClipboard() {
        guard let original = class_getClassMethod(self, #selector(getter: general)),
              let replacement = class_getClassMethod(self, #selector(testClipboard)) else { return }
        method_exchangeImplementations(original, replacement)
    }
}

private extension SwiftTermSurface {
    var contents: String { String(decoding: terminal.getBufferAsData(), as: UTF8.self) }
}
