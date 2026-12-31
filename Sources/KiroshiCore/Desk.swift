#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// One terminal on the desk, running or not.
public struct Pane: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    /// Absolute path.
    public var folder: String
    public var groupID: UUID?
    public var frame: CGRect
    public var lastUsed: Int
    /// Higher is closer to the user. Nil until the order is changed.
    public var stackOrder: Int?
    /// Present while the pane is enlarged in place.
    public var expansion: Expansion?
    /// What the "run again" button does. Nil when nothing was running.
    public var resume: ResumeAction?
    /// How the program that was running asked to be brought back, which is better than typing its command again.
    public var program: ResumableProgram?

    public init(
        id: UUID = UUID(),
        title: String,
        folder: String,
        groupID: UUID? = nil,
        frame: CGRect,
        lastUsed: Int = 0,
        expansion: Expansion? = nil,
        resume: ResumeAction? = nil,
        program: ResumableProgram? = nil
    ) {
        self.id = id
        self.title = title
        self.folder = folder
        self.groupID = groupID
        self.frame = frame
        self.lastUsed = lastUsed
        self.expansion = expansion
        self.resume = resume
        self.program = program
    }
}

/// How to undo an in-place enlargement.
public struct Expansion: Codable, Equatable, Sendable {
    public struct Move: Codable, Equatable, Sendable {
        public var from: CGPoint
        public var to: CGPoint

        public init(from: CGPoint, to: CGPoint) {
            self.from = from
            self.to = to
        }
    }

    public var originalSize: CGSize
    /// Panes pushed aside to make room, by pane id.
    public var moves: [UUID: Move]

    public init(originalSize: CGSize, moves: [UUID: Move]) {
        self.originalSize = originalSize
        self.moves = moves
    }
}

public struct PaneGroup: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String

    public init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

public struct Shortcut: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var command: String

    public init(id: UUID = UUID(), name: String, command: String) {
        self.id = id
        self.name = name
        self.command = command
    }

    /// As it can be saved and typed into a shell: one line, with a name. Nil without a command.
    public var cleaned: Shortcut? {
        let command = singleLine(command), name = singleLine(name)
        guard !command.isEmpty else { return nil }
        return Shortcut(id: id, name: name.isEmpty ? command : name, command: command)
    }
}

public func singleLine(_ text: String) -> String {
    String(String.UnicodeScalarView(text.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : $0 }))
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

public enum ThemeChoice: String, Codable, Sendable {
    case system, light, dark
}

public struct Desk: Codable, Equatable, Sendable {
    public var panes: [Pane]
    public var groups: [PaneGroup]
    public var shortcuts: [Shortcut]
    /// Most recent last.
    public var closedPanes: [Pane]
    public var camera: Camera
    public var theme: ThemeChoice
    public var lastFolder: String
    public var useCounter: Int

    public init(
        panes: [Pane] = [],
        groups: [PaneGroup] = [],
        shortcuts: [Shortcut] = [],
        closedPanes: [Pane] = [],
        camera: Camera = Camera(),
        theme: ThemeChoice = .system,
        lastFolder: String,
        useCounter: Int = 0
    ) {
        self.panes = panes
        self.groups = groups
        self.shortcuts = shortcuts
        self.closedPanes = closedPanes
        self.camera = camera
        self.theme = theme
        self.lastFolder = lastFolder
        self.useCounter = useCounter
    }

    public func pane(_ id: UUID) -> Pane? {
        panes.first { $0.id == id }
    }

    public func group(_ id: UUID) -> PaneGroup? {
        groups.first { $0.id == id }
    }

    /// Panes of a group, or the loose ones when `groupID` is nil.
    public func panes(in groupID: UUID?) -> [Pane] {
        panes.filter { $0.groupID == groupID }
    }

    public func bounds(of paneIDs: [UUID]) -> CGRect? {
        boundingBox(panes.filter { paneIDs.contains($0.id) }.map(\.frame))
    }

    /// The last used pane decides where the next terminal opens.
    public mutating func markUsed(_ paneID: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        useCounter += 1
        panes[index].lastUsed = useCounter
        lastFolder = panes[index].folder
    }

    public mutating func changeFolder(of paneID: UUID, to folder: String) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        panes[index].folder = folder
        if panes[index].lastUsed == useCounter { lastFolder = folder }
    }

    /// Another command, or none. The program of the earlier one no longer counts.
    public mutating func setResume(_ action: ResumeAction?, of paneID: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        panes[index].resume = action
        panes[index].program = nil
    }

    public mutating func setProgram(_ program: ResumableProgram?, of paneID: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        panes[index].program = program
    }

    public mutating func renamePane(_ paneID: UUID, to title: String) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        panes[index].title = title
    }

    public mutating func renameGroup(_ groupID: UUID, to name: String) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].name = name
    }

    public func moving(_ paneIDs: [UUID], by delta: CGSize) -> Desk {
        var desk = self
        for index in panes.indices where paneIDs.contains(panes[index].id) {
            desk.panes[index].frame.origin.x += snapped(delta.width)
            desk.panes[index].frame.origin.y += snapped(delta.height)
        }
        return desk
    }

    public mutating func closePane(_ paneID: UUID) {
        guard let index = panes.firstIndex(where: { $0.id == paneID }) else { return }
        var pane = panes.remove(at: index)
        if let expansion = pane.expansion { pane.frame.size = expansion.originalSize }
        pane.expansion = nil
        closedPanes = (closedPanes + [pane]).suffix(rememberedClosedPanes)
        removeEmptyGroups()
    }

    @discardableResult
    public mutating func reopenLastClosed() -> UUID? {
        guard var pane = closedPanes.popLast() else { return nil }
        if !groups.contains(where: { $0.id == pane.groupID }) { pane.groupID = nil }
        let isTaken = panes.contains { $0.frame.isNear(pane.frame, within: 0) }
        panes.append(pane)
        if isTaken { place(pane.id) }
        return pane.id
    }
}

private let rememberedClosedPanes = 10

func boundingBox(_ frames: [CGRect]) -> CGRect? {
    guard let first = frames.first else { return nil }
    return frames.dropFirst().reduce(first) { $0.union($1) }
}
