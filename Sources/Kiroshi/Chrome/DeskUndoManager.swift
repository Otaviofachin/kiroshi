import Foundation

/// Every window has its own undo, which answers ⌘Z before the app does. This one undoes what was done to the desk.
final class DeskUndoManager: UndoManager {
    private let controller: DeskController

    init(controller: DeskController) {
        self.controller = controller
        super.init()
    }

    override var canUndo: Bool { controller.canUndo }
    override var undoMenuItemTitle: String { "Desfazer" }

    override func undo() {
        controller.undo()
    }
}
