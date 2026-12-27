import AppKit
import XCTest
@testable import Kiroshi

@MainActor
final class MainMenuTests: XCTestCase {
    /// Without an application, menus ignore every key.
    override func setUp() async throws {
        _ = NSApplication.shared
    }

    func testPlainKeysAreNeverShortcuts() {
        let menu = makeMainMenu()
        for key in ["\r", "t", "w", "0", "+", "-", "c", "v", "a", "q", "m", "h", "f"] {
            XCTAssertFalse(menu.performKeyEquivalent(with: event(key, [])), key.debugDescription)
            XCTAssertFalse(menu.performKeyEquivalent(with: event(key, .control)), "ctrl+" + key.debugDescription)
        }
    }

    func testShortcutsReachTheirCommands() throws {
        let expected: [(String, NSEvent.ModifierFlags, Selector)] = [
            ("t", .command, #selector(DeskWindowController.newTerminal(_:))),
            ("t", [.command, .shift], #selector(DeskWindowController.reopenLastClosed(_:))),
            ("w", .command, #selector(DeskWindowController.closeTerminal(_:))),
            ("\r", .command, #selector(DeskWindowController.toggleEnlarged(_:))),
            ("0", .command, #selector(DeskWindowController.showAll(_:))),
            ("a", [.command, .shift], #selector(DeskWindowController.goToNextWaiting(_:))),
        ]
        let items = makeMainMenu().items.flatMap { $0.submenu?.items ?? [] }
        for (key, modifiers, action) in expected {
            let item = try XCTUnwrap(items.first { $0.keyEquivalent == key && $0.keyEquivalentModifierMask == modifiers }, key)
            XCTAssertEqual(item.action, action)
        }
    }

    /// With shift held, the keyboard sends a capital letter. Only the system builds that event as it really is.
    func testTheNextOneWaitingAnswersToItsKeys() throws {
        let letterA: CGKeyCode = 0
        let press = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: letterA, keyDown: true))
        press.flags = [.maskCommand, .maskShift]
        let menu = makeMainMenu(), target = Recorder()
        let item = try XCTUnwrap(menu.items.flatMap { $0.submenu?.items ?? [] }.first { $0.title == "Ir ao Próximo Esperando" })
        item.target = target
        item.action = #selector(Recorder.record(_:))
        XCTAssertTrue(menu.performKeyEquivalent(with: XCTUnwrap(NSEvent(cgEvent: press))))
        XCTAssertEqual(target.count, 1)
    }

    private func event(_ key: String, _ modifiers: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: key == "\r" ? 36 : 0
        )!
    }
}

private final class Recorder: NSObject {
    private(set) var count = 0

    @objc func record(_ sender: NSObject?) {
        count += 1
    }
}
