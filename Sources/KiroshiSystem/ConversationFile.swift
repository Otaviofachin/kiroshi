import Foundation

/// Where Claude Code leaves the id of the conversation open in a terminal.
public struct ConversationFile: Sendable {
    private let file: URL

    public init(support: SupportDirectory, paneID: UUID) {
        file = support.conversationFile(for: paneID)
    }

    /// Goes into a command line, so nothing but a well formed id is accepted.
    public var sessionID: String? {
        guard let contents = try? Data(contentsOf: file),
              let conversation = try? JSONDecoder().decode(Conversation.self, from: contents),
              UUID(uuidString: conversation.sessionID) != nil
        else { return nil }
        return conversation.sessionID
    }

    public func remove() {
        try? FileManager.default.removeItem(at: file)
    }
}

private struct Conversation: Decodable {
    let sessionID: String

    enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
    }
}
