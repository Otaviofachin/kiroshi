import Darwin
import Foundation

/// Held by the copy of the app that is showing the desk. The system lets go of it even after a crash.
public final class DeskLock: Sendable {
    private let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
        let holder = Array(String(getpid()).utf8)
        ftruncate(descriptor, 0)
        write(descriptor, holder, holder.count)
    }

    deinit {
        close(descriptor)
    }

    /// Nil when another copy holds it.
    public static func take(_ file: URL) throws -> DeskLock? {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // `O_CLOEXEC` keeps it from the shells, which may outlive the app.
        let descriptor = open(file.path, O_RDWR | O_CREAT | O_EXLOCK | O_NONBLOCK | O_CLOEXEC, 0o600)
        if descriptor >= 0 { return DeskLock(descriptor: descriptor) }
        guard errno == EWOULDBLOCK else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return nil
    }

    /// The last process to take it. Only worth asking after being refused.
    public static func holder(of file: URL) -> pid_t? {
        (try? String(contentsOf: file, encoding: .utf8)).flatMap { pid_t($0) }
    }
}
