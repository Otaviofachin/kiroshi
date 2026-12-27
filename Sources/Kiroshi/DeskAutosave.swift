import Foundation
import KiroshiCore
import os

private let logger = Logger(subsystem: "io.github.otaviofachin.kiroshi", category: "state")

/// Saves the desk shortly after it changes, so a crash loses little.
final class DeskAutosave {
    private let controller: DeskController
    private let delay: Duration
    private let save: (Desk) throws -> Void
    private var saved: Desk
    private var pending: Task<Void, Never>?
    private var hasFailed = false
    private var isFinished = false

    init(controller: DeskController, delay: Duration = .seconds(1), save: @escaping (Desk) throws -> Void) {
        self.controller = controller
        self.delay = delay
        self.save = save
        saved = controller.desk
        keepUpdated { [weak self] in
            guard let self, !isFinished else { return }
            if self.controller.desk != saved { schedule() }
        }
    }

    /// Saves what is missing. Terminals ending afterwards do not change what was saved.
    func finish() {
        guard !isFinished else { return }
        isFinished = true
        pending?.cancel()
        saveChanges()
    }

    /// Counted from the first change, because a desk that never stops changing must be saved too.
    private func schedule() {
        guard pending == nil else { return }
        pending = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            pending = nil
            saveChanges()
        }
    }

    private func saveChanges() {
        let desk = controller.desk
        guard desk != saved else { return }
        do {
            try save(desk)
            saved = desk
            hasFailed = false
        } catch {
            logger.error("Não consegui salvar a mesa: \(error.localizedDescription, privacy: .public)")
            if !hasFailed { controller.notify("Não consegui salvar a mesa. Vou tentar de novo na próxima mudança.") }
            hasFailed = true
        }
    }
}
