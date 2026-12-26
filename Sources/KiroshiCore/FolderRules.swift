import Foundation

extension Desk {
    /// The folder last used in the group, or on the whole desk for a loose terminal.
    public func folderForNewPane(in groupID: UUID?) -> String {
        let members = groupID == nil ? panes : panes(in: groupID)
        let lastUsed = members.filter { $0.lastUsed > 0 }.max { $0.lastUsed < $1.lastUsed }
        if let lastUsed { return lastUsed.folder }
        return (groupID == nil ? nil : members.first?.folder) ?? lastFolder
    }
}

/// Short folder name for a title: from the repository name when inside one, otherwise from the home folder.
public func folderLabel(path: String, home: String, repositoryRoot: String?) -> String {
    if let repositoryRoot, let inside = relativePath(of: path, to: repositoryRoot) {
        return (repositoryRoot as NSString).lastPathComponent + inside
    }
    if let inside = relativePath(of: path, to: home) { return "~" + inside }
    return path
}

/// Remaining path including its leading slash, or nil when `path` is not inside `parent`.
private func relativePath(of path: String, to parent: String) -> String? {
    if path == parent { return "" }
    return path.hasPrefix(parent + "/") ? String(path.dropFirst(parent.count)) : nil
}
