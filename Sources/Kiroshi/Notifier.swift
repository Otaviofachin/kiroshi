import Foundation
import KiroshiCore

/// Posts a notice when a terminal starts to need the user. Takes it back when it no longer does or when it is opened.
func connectNotifier(to controller: DeskController, post: @escaping (UUID, String) -> Void, withdraw: @escaping (UUID) -> Void) {
    controller.onStatusChange = { [weak controller] id, old, new in
        guard new.needsYou else {
            if old.needsYou { withdraw(id) }
            return
        }
        guard let controller, let pane = controller.desk.pane(id) else { return }
        let group = controller.desk.groups.first { $0.id == pane.groupID }
        notificationText(paneTitle: pane.title, groupName: group?.name, from: old, to: new, isAppActive: controller.isAppActive)
            .map { post(id, $0) }
    }
    controller.onOpen = { [weak controller] id in
        // A permission stays pending after the terminal is opened.
        if controller?.statuses[id]?.needsYou == true { withdraw(id) }
    }
}
