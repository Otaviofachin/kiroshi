import Foundation
import KiroshiCore

/// What to type for the shell to run what is in the `ProgramFile` of its terminal.
public let resumeProgramCommand = "_kiroshi_resume"

/// Takes the program to resume to the shell of a terminal. Typing it would make the shell read the arguments as code.
public struct ProgramFile: Sendable {
    private let file: URL

    init(file: URL) {
        self.file = file
    }

    /// Starts with the folder. Each item ends with the only character that no path or argument can have.
    public func write(_ arguments: [String], folder: String) throws {
        let contents = Data(([folder] + arguments).map { $0 + "\0" }.joined().utf8)
        guard FileManager.default.createFile(atPath: file.path, contents: contents, attributes: [.posixPermissions: 0o600])
        else { throw CocoaError(.fileWriteUnknown) }
    }

    public func remove() {
        try? FileManager.default.removeItem(at: file)
    }
}
