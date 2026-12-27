import Foundation
import KiroshiCore

public enum LoadedState: Equatable, Sendable {
    case empty
    case desk(Desk)
    /// The file was kept under another name, so saving again does not destroy it.
    case unreadable(savedAs: URL)
}

/// The desk saved between one opening and the next.
public struct StateStore: Sendable {
    private static let version = 1

    public let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func load(now: Date) -> LoadedState {
        guard FileManager.default.fileExists(atPath: file.path) else { return .empty }
        guard let contents = try? Data(contentsOf: file),
              let saved = try? JSONDecoder().decode(SavedState.self, from: contents),
              saved.version == Self.version
        else { return .unreadable(savedAs: setAside(now: now)) }
        return .desk(saved.desk)
    }

    /// Replaces the file in one step, so a crash in the middle leaves the previous one.
    public func save(_ desk: Desk) throws {
        let manager = FileManager.default
        let folder = file.deletingLastPathComponent()
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let contents = try JSONEncoder().encode(SavedState(version: Self.version, desk: desk))
        let draft = folder.appending(path: ".state-\(UUID().uuidString).json")
        guard manager.createFile(atPath: draft.path, contents: contents, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        guard rename(draft.path, file.path) == 0 else {
            let failure = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            try? manager.removeItem(at: draft)
            throw failure
        }
    }

    private func setAside(now: Date) -> URL {
        let folder = file.deletingLastPathComponent()
        let name = "state-corrompido-\(timestamp(now))"
        let candidates = [name] + (2...99).map { "\(name)-\($0)" }
        let destination = candidates.lazy
            .map { folder.appending(path: $0 + ".json") }
            .first { !FileManager.default.fileExists(atPath: $0.path) }
        guard let destination, rename(file.path, destination.path) == 0 else { return file }
        return destination
    }

    private func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter.string(from: date)
    }
}

private struct SavedState: Codable {
    let version: Int
    let desk: Desk
}
