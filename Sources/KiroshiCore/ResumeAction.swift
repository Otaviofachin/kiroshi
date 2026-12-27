import Foundation

/// What can be run again in a terminal whose command did not end by itself.
public enum ResumeAction: Codable, Equatable, Sendable {
    case command(String)
    case conversation(id: String?)

    public var commandLine: String {
        switch self {
        case .command(let command): command
        case .conversation(let id?): "claude --resume \(id)"
        case .conversation(nil): "claude --continue"
        }
    }

    public var buttonTitle: String {
        switch self {
        case .command(let command): "Rodar \(command)"
        case .conversation: "Retomar conversa"
        }
    }
}

/// The shell reports only this much of a command, and half a command must not run.
private let reportedCommandLimit = 2000

/// Nil when the command should not be saved: a leading space asks for that, as in the shell history.
public func resumeAction(for typed: String) -> ResumeAction? {
    guard let first = typed.unicodeScalars.first, first != " ", typed.unicodeScalars.count < reportedCommandLimit,
          !typed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    else { return nil }
    let command = droppingFolderChanges(typed).trimmingCharacters(in: .whitespaces)
    let words = SimpleCommand(startOf: command).words
    guard let program = words.first, !["exit", "logout", "exec"].contains(program) else { return nil }
    let options = Array(words.dropFirst())
    return program == "claude" && opensConversation(options)
        ? .conversation(id: resumedConversation(options))
        : .command(command)
}

/// The terminal already opens in the folder the command changed to.
private func droppingFolderChanges(_ command: String) -> String {
    let first = SimpleCommand(startOf: command)
    guard first.words.first == "cd", let next = first.next else { return command }
    return droppingFolderChanges(next)
}

/// `claude mcp list` or `claude -p` end by themselves, unlike `claude` or `claude "a question"`.
private func opensConversation(_ options: [String]) -> Bool {
    let isSubcommand = options.first.map { $0.allSatisfy { $0.isLowercase || $0 == "-" } && !$0.hasPrefix("-") } ?? false
    return !isSubcommand && !options.contains("-p") && !options.contains("--print")
}

private func resumedConversation(_ options: [String]) -> String? {
    for (index, option) in options.enumerated() {
        let candidate: String? = if option.hasPrefix("--resume=") {
            String(option.dropFirst("--resume=".count))
        } else if option == "--resume" || option == "-r" {
            options.dropFirst(index + 1).first
        } else {
            nil
        }
        if let candidate, UUID(uuidString: candidate) != nil { return candidate }
    }
    return nil
}

/// The beginning of a command line, up to the first operator. Words keep their quotes.
private struct SimpleCommand {
    private(set) var words: [String] = []
    /// What runs after `&&`, if that is what comes next.
    private(set) var next: String?

    init(startOf line: String) {
        var word = "", quote: Character?, isEscaped = false, position = line.startIndex
        while position < line.endIndex {
            let character = line[position]
            let isPlain = quote == nil && !isEscaped
            if isPlain, "&|;<>()".contains(character) { break }
            if isPlain, character == " " {
                if !word.isEmpty { words.append(word) }
                word = ""
            } else {
                word.append(character)
            }
            if isPlain, "\"'".contains(character) { quote = character } else if !isEscaped, character == quote { quote = nil }
            isEscaped = !isEscaped && character == "\\" && quote != "'"
            position = line.index(after: position)
        }
        if !word.isEmpty { words.append(word) }
        if line[position...].hasPrefix("&&") { next = line[position...].dropFirst(2).trimmingCharacters(in: .whitespaces) }
    }
}
