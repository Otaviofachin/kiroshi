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

/// A leading space asks for a command not to be saved, as in the shell history.
public func isPrivate(_ command: String) -> Bool {
    command.unicodeScalars.first == " "
}

/// Nil when the command should not be saved.
/// - Parameter expanded: the command without aliases. Only tells what it opens, and is never saved.
public func resumeAction(for typed: String, expanded: String? = nil) -> ResumeAction? {
    guard !isPrivate(typed), typed.unicodeScalars.count < reportedCommandLimit,
          !typed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    else { return nil }
    let command = droppingFolderChanges(typed).trimmingCharacters(in: .whitespaces)
    let words = SimpleCommand(startOf: command).words
    // What was suspended, as in `fg` or `%1`, means nothing to a new shell.
    guard !command.isEmpty, !["exit", "logout", "exec", "fg"].contains(words.first), !command.hasPrefix("%") else { return nil }
    let conversation = words.first == "claude"
        ? conversation(openedBy: words)
        : conversation(openedBy: words, standingFor: expanded)
    return conversation ?? .command(command)
}

/// The options of an alias come first in the expansion, so only what was typed shows a subcommand after them.
private func conversation(openedBy typed: [String], standingFor expanded: String?) -> ResumeAction? {
    guard let expanded, expanded.unicodeScalars.count < reportedCommandLimit, opensConversation(Array(typed.dropFirst()))
    else { return nil }
    return conversation(openedBy: SimpleCommand(startOf: droppingFolderChanges(expanded)).words)
}

private func conversation(openedBy words: [String]) -> ResumeAction? {
    let options = Array(words.dropFirst())
    guard words.first == "claude", opensConversation(options) else { return nil }
    return .conversation(id: resumedConversation(options))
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
    /// What runs after `&&` or `;`, if that is what comes next. The shell shows `;` as a new line when it expands aliases.
    private(set) var next: String?

    init(startOf line: String) {
        var word = "", quote: Character?, isEscaped = false, position = line.startIndex
        while position < line.endIndex {
            let character = line[position]
            let isPlain = quote == nil && !isEscaped
            if isPlain, "&|;<>()\n".contains(character) { break }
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
        let rest = line[position...]
        guard let separator = ["&&", ";", "\n"].first(where: rest.hasPrefix) else { return }
        next = rest.dropFirst(separator.count).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
