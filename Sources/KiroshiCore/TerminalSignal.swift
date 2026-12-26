import Foundation

/// Something the shell or a program told the terminal through an escape sequence.
public enum TerminalSignal: Equatable, Sendable {
    case folder(String)
    case ready
    case commandStarted(String)
    case commandFinished(exitCode: Int)
    case attention
}

/// - Parameter localHosts: names of this machine; a folder reported by another one comes from `ssh` and is ignored.
public func terminalSignal(code: Int, payload: [UInt8], localHosts: Set<String>) -> TerminalSignal? {
    guard let text = String(bytes: payload, encoding: .utf8) else { return nil }
    switch code {
    case 7: return folderSignal(text, localHosts: localHosts)
    case 133: return commandSignal(text)
    default: return nil
    }
}

private func folderSignal(_ text: String, localHosts: Set<String>) -> TerminalSignal? {
    let scheme = "file://"
    guard text.hasPrefix(scheme) else { return nil }
    let location = text.dropFirst(scheme.count)
    guard let slash = location.firstIndex(of: "/") else { return nil }
    let host = location[..<slash].lowercased()
    let isLocal = host.isEmpty || host == "localhost" || localHosts.contains { $0.lowercased() == host }
    guard isLocal else { return nil }
    return String(location[slash...]).removingPercentEncoding.map(TerminalSignal.folder)
}

private func commandSignal(_ text: String) -> TerminalSignal? {
    let fields = text.split(separator: ";", omittingEmptySubsequences: false)
    switch fields.first {
    case "B":
        return .ready
    case "C":
        let key = "cmdline_url="
        guard let field = fields.first(where: { $0.hasPrefix(key) }) else { return .commandStarted("") }
        return String(field.dropFirst(key.count)).removingPercentEncoding.map(TerminalSignal.commandStarted)
    case "D":
        guard fields.count > 1 else { return .commandFinished(exitCode: 0) }
        return Int(fields[1]).map { .commandFinished(exitCode: $0) }
    default:
        return nil
    }
}
