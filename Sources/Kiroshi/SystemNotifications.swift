import Foundation
import os
import UserNotifications

private let logger = Logger(subsystem: "io.github.otaviofachin.kiroshi", category: "notifications")

/// The notifications of macOS, at most one for each terminal.
final class SystemNotifications: NSObject {
    private let center = UNUserNotificationCenter.current()
    private let open: (UUID) -> Void
    /// What is still worth showing. The first notice waits for the user to allow notifications.
    private var texts: [UUID: String] = [:]

    /// Nil outside an app bundle, where the system would end the process.
    init?(open: @escaping (UUID) -> Void) {
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        self.open = open
        super.init()
        center.delegate = self
    }

    func post(_ id: UUID, _ text: String) {
        texts[id] = text
        Task {
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]), texts[id] == text else { return }
                try await center.add(request(id, text))
            } catch {
                logger.error("Não consegui avisar: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func withdraw(_ id: UUID) {
        texts[id] = nil
        center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
    }

    private func request(_ id: UUID, _ text: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.body = text
        content.sound = .default
        return UNNotificationRequest(identifier: id.uuidString, content: content, trigger: nil)
    }
}

extension SystemNotifications: UNUserNotificationCenterDelegate {
    /// The system calls this outside the main thread.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let id = UUID(uuidString: response.notification.request.identifier)
        completionHandler()
        guard let id else { return }
        Task { @MainActor in open(id) }
    }
}
