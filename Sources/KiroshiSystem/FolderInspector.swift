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

/// The folder itself, or what is left of the way to it. `home` when nothing but the top of the disk is left.
public func nearestExistingFolder(to path: String, home: String) -> String {
    guard path != "/" else { return path }
    var folder = path
    while folder.hasPrefix("/"), folder != "/" {
        var isFolder: ObjCBool = false
        if FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder), isFolder.boolValue {
            return folder == "/Volumes" ? home : folder
        }
        folder = (folder as NSString).deletingLastPathComponent
    }
    return home
}
