import Foundation

/// Which of these commands the user's shell finds. An app opened from the Finder does not know the user's `PATH`,
/// so the shell itself is asked. Gives up on a configuration slower than `limit`.
public func installedTools(_ names: [String], launch: ShellLaunch, limit: Duration = .seconds(5)) async -> [String] {
    let marker = "kiroshi-tool:"
    let checks = names.map { "command -v \($0) >/dev/null 2>&1 && echo \(marker)\($0)" }
    let output = await shellOutput(of: (checks + ["true"]).joined(separator: "; "), launch: launch, limit: limit)
    let lines = Set(output.split(whereSeparator: \.isNewline).map(String.init))
    return names.filter { lines.contains(marker + $0) }
}

/// The output goes to a file: with a pipe, anything the user's configuration leaves running would keep it open.
private func shellOutput(of script: String, launch: ShellLaunch, limit: Duration) async -> String {
    let file = FileManager.default.temporaryDirectory.appending(path: "kiroshi-\(UUID().uuidString)")
    guard FileManager.default.createFile(atPath: file.path, contents: nil),
          let output = try? FileHandle(forWritingTo: file) else { return "" }
    defer {
        try? output.close()
        try? FileManager.default.removeItem(at: file)
    }
    let shell = Process()
    shell.executableURL = URL(filePath: launch.executable)
    shell.arguments = ["-l", "-i", "-c", script]
    shell.environment = launch.environment
    shell.standardInput = FileHandle.nullDevice
    shell.standardError = FileHandle.nullDevice
    shell.standardOutput = output
    guard await finishes(shell, within: limit) else { return "" }
    return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
}

private func finishes(_ process: Process, within limit: Duration) async -> Bool {
    let (ends, end) = AsyncStream.makeStream(of: Void.self)
    process.terminationHandler = { _ in end.finish() }
    guard (try? process.run()) != nil else { return false }
    let deadline = Task {
        try await Task.sleep(for: limit)
        // An interactive shell ignores a polite request.
        kill(process.processIdentifier, SIGKILL)
    }
    for await _ in ends {}
    deadline.cancel()
    return process.terminationReason == .exit
}
