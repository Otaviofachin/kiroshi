import AppKit
import KiroshiCore
import SwiftUI

/// Small form with one field to name something.
struct NameForm: View {
    let question: NameQuestion
    let finish: (String?) -> Void
    @State private var name: String

    init(question: NameQuestion, finish: @escaping (String?) -> Void) {
        self.question = question
        self.finish = finish
        _name = State(initialValue: question.current)
    }

    var body: some View {
        FormLayout(
            title: question.title,
            confirmation: question.confirmation,
            canConfirm: !singleLine(name).isEmpty,
            confirm: { finish(name) },
            cancel: { finish(nil) }
        ) {
            LabeledField(label: "Nome", isFirst: true, text: $name)
        }
    }
}

struct ShortcutForm: View {
    let shortcut: Shortcut?
    let finish: (ShortcutAnswer?) -> Void
    @State private var name: String
    @State private var command: String

    init(shortcut: Shortcut?, finish: @escaping (ShortcutAnswer?) -> Void) {
        self.shortcut = shortcut
        self.finish = finish
        _name = State(initialValue: shortcut?.name ?? "")
        _command = State(initialValue: shortcut?.command ?? "")
    }

    var body: some View {
        FormLayout(
            title: shortcut == nil ? "Criar atalho" : "Editar atalho",
            confirmation: shortcut == nil ? "Criar e abrir" : "Salvar",
            canConfirm: !singleLine(command).isEmpty,
            confirm: { finish(.save(Shortcut(id: shortcut?.id ?? UUID(), name: name, command: command))) },
            cancel: { finish(nil) },
            remove: shortcut == nil ? nil : { finish(.remove) }
        ) {
            LabeledField(label: "Nome", placeholder: "Claude", isFirst: true, text: $name)
            LabeledField(label: "Comando que roda ao abrir", placeholder: "claude", isCode: true, text: $command)
        }
    }
}

private struct FormLayout<Fields: View>: View {
    let title: String
    let confirmation: String
    let canConfirm: Bool
    let confirm: () -> Void
    let cancel: () -> Void
    var remove: (() -> Void)?
    @ViewBuilder let fields: Fields

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            fields
            HStack {
                if let remove { Button("Remover", role: .destructive, action: remove) }
                Spacer()
                Button("Cancelar", role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button(confirmation, action: confirm).keyboardShortcut(.defaultAction).disabled(!canConfirm)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 380)
    }
}

private struct LabeledField: View {
    let label: String
    var placeholder = ""
    var isCode = false
    var isFirst = false
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            TextField(label, text: $text, prompt: Text(placeholder))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(isCode ? .body.monospaced() : .body)
                .autocorrectionDisabled()
                .focused($isFocused)
                .onAppear { isFocused = isFirst }
        }
    }
}

extension NSWindow {
    /// Shows a form over the window and waits for its answer.
    func ask<Answer: Sendable, Form: View>(_ makeForm: (@escaping (Answer?) -> Void) -> Form) async -> Answer? {
        await withCheckedContinuation { continuation in
            let sheet = NSWindow()
            sheet.styleMask = [.titled]
            sheet.contentViewController = NSHostingController(rootView: makeForm { [weak self] answer in
                guard let self, sheet.sheetParent != nil else { return }
                endSheet(sheet)
                continuation.resume(returning: answer)
            })
            beginSheet(sheet)
        }
    }
}
