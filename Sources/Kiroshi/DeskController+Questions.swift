import Foundation
import KiroshiCore

/// Commands that need an answer from the user first.
extension DeskController {
    func askForNewGroup(with ids: [UUID]) {
        Task {
            let question = NameQuestion(title: "Nome do grupo", current: "", confirmation: "Criar grupo")
            guard let name = await askName(question) else { return }
            createGroup(with: ids, name: name)
        }
    }

    func askToRenamePane(_ id: UUID) {
        guard let pane = desk.pane(id) else { return }
        Task {
            let question = NameQuestion(title: "Renomear terminal", current: pane.title, confirmation: "Salvar")
            guard let name = await askName(question) else { return }
            renamePane(id, to: name)
        }
    }

    func askToRenameGroup(_ id: UUID) {
        guard let group = desk.group(id) else { return }
        Task {
            let question = NameQuestion(title: "Renomear grupo", current: group.name, confirmation: "Salvar")
            guard let name = await askName(question) else { return }
            renameGroup(id, to: name)
        }
    }

    /// A new shortcut opens right away: whoever creates one wants to use it.
    func askForNewShortcut(in groupID: UUID?, near point: CGPoint?) {
        Task {
            guard case .save(let answer) = await askShortcut(nil), let shortcut = saveShortcut(answer) else { return }
            openPane(running: shortcut, in: groupID, near: point)
        }
    }

    func askToEditShortcut(_ shortcut: Shortcut) {
        Task {
            switch await askShortcut(shortcut) {
            case .save(let answer): saveShortcut(answer)
            case .remove: removeShortcut(shortcut.id)
            case nil: break
            }
        }
    }
}
