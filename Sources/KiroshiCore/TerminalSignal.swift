import Foundation

/// Something the shell or a program told the terminal through an escape sequence.
public enum TerminalSignal: Equatable, Sendable {
    case folder(String)
    case ready
    /// As typed and, when an alias may open a conversation, as the shell understood it.
    case commandStarted(String, expanded: String? = nil)
    case commandFinished(exitCode: Int)
    case attention
}

/// - Parameter token: known only by the shell of this terminal. Anything printed on the screen, even by another machine
///   through `ssh`, can imitate the shell, so its reports only count with the token. Nil when the shell reports nothing.
public func terminalSignal(code: Int, payload: [UInt8], token: String?) -> TerminalSignal? {
    guard let text = String(bytes: payload, encoding: .utf8) else { return nil }
    switch code {
    case 7: return token.flatMap { folderSignal(text, token: $0) }
    case 133: return token.flatMap { commandSignal(text, token: $0) }
    case 9, 777: return isNotice(text, code: code) ? .attention : nil
    default: return nil
    }
}

/// `file://machine/folder?kiroshi=token`
private func folderSignal(_ text: String, token: String) -> TerminalSignal? {
    let scheme = "file://", proof = "?kiroshi=" + token
    guard text.hasPrefix(scheme), text.hasSuffix(proof) else { return nil }
    let location = text.dropFirst(scheme.count).dropLast(proof.count)
    guard let slash = location.firstIndex(of: "/") else { return nil }
    return String(location[slash...]).removingPercentEncoding.map(TerminalSignal.folder)
}

private func commandSignal(_ text: String, token: String) -> TerminalSignal? {
    let fields = text.split(separator: ";", omittingEmptySubsequences: false)
    guard fields.contains("kiroshi=" + token) else { return nil }
    switch fields.first {
    case "B":
        return .ready
    case "C":
        guard let typed = decodedField("cmdline_url=", in: fields) else { return nil }
        return .commandStarted(typed, expanded: decodedField("expanded_url=", in: fields))
    case "D":
        return Int(fields[1]).map { .commandFinished(exitCode: $0) }
    default:
        return nil
    }
}

private func decodedField(_ key: String, in fields: [Substring]) -> String? {
    fields.first { $0.hasPrefix(key) }.flatMap { String($0.dropFirst(key.count)).removingPercentEncoding }
}

/// OSC 9 also carries progress bars and other `number;value` reports, and OSC 777 the inner messages of Warp's plugin.
private func isNotice(_ text: String, code: Int) -> Bool {
    let fields = text.split(separator: ";", omittingEmptySubsequences: false)
    if code == 777 { return fields.count > 1 && fields[0] == "notify" && !fields[1].hasPrefix("warp://") }
    let isReport = fields.count > 1 && Int(fields[0]) != nil
    return !text.isEmpty && !isReport
}
