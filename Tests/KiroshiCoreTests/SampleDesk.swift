#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
@testable import KiroshiCore

let groupA = UUID(), groupB = UUID()
let a1 = UUID(), a2 = UUID(), a3 = UUID(), b1 = UUID()

/// Same arrangement as the approved prototype.
let sampleDesk = Desk(
    panes: [
        Pane(id: a1, title: "Claude", folder: "/u/p/loja-api", groupID: groupA, frame: CGRect(x: 0, y: 0, width: 460, height: 360)),
        Pane(id: a2, title: "Front", folder: "/u/p/loja-web", groupID: groupA, frame: CGRect(x: 480, y: 0, width: 380, height: 170)),
        Pane(id: a3, title: "Back", folder: "/u/p/loja-api", groupID: groupA, frame: CGRect(x: 480, y: 190, width: 380, height: 170)),
        Pane(id: b1, title: "Codex", folder: "/u/p/painel", groupID: groupB, frame: CGRect(x: 1000, y: 0, width: 460, height: 360)),
    ],
    groups: [PaneGroup(id: groupA, name: "Exportar pedidos em CSV"), PaneGroup(id: groupB, name: "Login com passkey")],
    lastFolder: "/u/p"
)

extension Desk {
    subscript(id: UUID) -> Pane {
        get { panes.first { $0.id == id }! }
        set { panes[panes.firstIndex { $0.id == id }!] = newValue }
    }

    /// Pairs of panes drawn on top of each other.
    var overlaps: [String] {
        panes.indices.flatMap { first in
            panes.indices.dropFirst(first + 1).compactMap { second in
                panes[first].frame.intersection(panes[second].frame).isEmpty ? nil : "\(panes[first].title)/\(panes[second].title)"
            }
        }
    }
}
