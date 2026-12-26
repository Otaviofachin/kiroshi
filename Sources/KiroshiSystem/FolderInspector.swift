import Foundation

/// Closest folder above `path` that holds a git repository or worktree.
public func repositoryRoot(containing path: String) -> String? {
    var folder = path
    while folder != "/" && !folder.isEmpty {
        if FileManager.default.fileExists(atPath: folder + "/.git") { return folder }
        folder = (folder as NSString).deletingLastPathComponent
    }
    return nil
}
