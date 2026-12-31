import Foundation

/// How a program asked to be brought back.
public struct ResumableProgram: Codable, Equatable, Sendable {
    /// The first one is the program: a name to look for in `PATH` or an absolute path.
    public let arguments: [String]
    /// The one it asked for, without which it does not come back.
    public let folder: String?
    /// Where it was running, when it did not ask for a folder.
    public let lastFolder: String?

    public init(arguments: [String], folder: String?, lastFolder: String? = nil) {
        self.arguments = arguments
        self.folder = folder
        self.lastFolder = lastFolder
    }

    /// Only to be read.
    public var name: String {
        showingHiddenCharacters(arguments.first?.split(separator: "/").last.map(String.init) ?? "")
    }

    public var buttonTitle: String { "Retomar \(name)" }

    /// Only to be read. What runs are the arguments, one by one.
    public var commandText: String {
        arguments.map { showingHiddenCharacters(quoted($0)) }.joined(separator: " ")
    }
}

private let unquotedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-=:,@%+~"))

private func quoted(_ argument: String) -> String {
    guard argument.isEmpty || !argument.unicodeScalars.allSatisfy(unquotedCharacters.contains) else { return argument }
    return "'" + argument.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// Some characters take no space or turn the writing around, and make a command look like another one.
private func showingHiddenCharacters(_ text: String) -> String {
    text.unicodeScalars.map { character in
        switch character.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned:
            "\\u{" + String(character.value, radix: 16, uppercase: true) + "}"
        default: String(character)
        }
    }.joined()
}
