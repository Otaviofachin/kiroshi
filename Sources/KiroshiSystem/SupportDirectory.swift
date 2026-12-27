import Foundation

/// Files the app keeps for itself.
public struct SupportDirectory: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public static var standard: SupportDirectory {
        SupportDirectory(root: URL.applicationSupportDirectory.appending(path: "Kiroshi"))
    }

    /// Used as `ZDOTDIR`, so it holds only what zsh should read.
    public var shell: URL { root.appending(path: "shell") }
    public var claudeSettings: URL { root.appending(path: "claude-settings.json") }
    public var conversations: URL { root.appending(path: "conversations") }
    public var programs: URL { root.appending(path: "programs") }
    public var state: URL { root.appending(path: "state.json") }
    public var lock: URL { root.appending(path: "desk.lock") }

    func conversationFile(for paneID: UUID) -> URL {
        conversations.appending(path: "\(paneID.uuidString).json")
    }

    func programFile(for paneID: UUID) -> URL {
        programs.appending(path: paneID.uuidString)
    }
}
