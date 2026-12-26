import AppKit
import XCTest
@testable import Kiroshi

@MainActor
final class MainMenuTests: XCTestCase {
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
        ]
        let items = makeMainMenu().items.flatMap { $0.submenu?.items ?? [] }
        for (key, modifiers, action) in expected {
            let item = try XCTUnwrap(items.first { $0.keyEquivalent == key && $0.keyEquivalentModifierMask == modifiers }, key)
            XCTAssertEqual(item.action, action)
        }
    }

    private func event(_ key: String, _ modifiers: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: key == "\r" ? 36 : 0
        )!
    }
}
