import CryptoKit
import Foundation
import KiroshiCore

/// What a program says about how to bring it back, through the Program Resume Protocol (OSC 7577, revision 0.6):
/// https://www.superlogical.com/rex/docs/build/program-resume
public struct ResumeReport: Equatable, Sendable {
    /// The process that the command brings back.
    public let owner: pid_t
    /// In seconds since 1970.
    public let time: Int
    /// Nil when there is nothing to resume: the program said so or asked for something that breaks a rule.
    public let program: ResumableProgram?

    public init(owner: pid_t, time: Int, program: ResumableProgram?) {
        self.owner = owner
        self.time = time
        self.program = program
    }
}

/// How far the time of a report may be from now, in seconds. Keeps recorded output from being played again.
private let acceptedDelay = 60
private let knownKeys: Set<Substring> = ["pid", "time", "mac", "argv", "cwd", "clear", "need"]

/// - Parameter token: given only to the programs of this terminal. Nil when the report does not prove that it knows it,
///   which is what happens with the text of a file or of another machine.
public func resumeReport(payload: [UInt8], token: String, now: Date) -> ResumeReport? {
    guard let body = provenBody(of: payload, token: token) else { return nil }
    let pairs = body.split(separator: ":", omittingEmptySubsequences: false).map(Pair.init)
    func number(_ key: Substring) -> Int? {
        pairs.first { $0.key == key }.flatMap { positiveNumber($0.value) }
    }
    guard let time = number("time"), abs(time - Int(now.timeIntervalSince1970)) <= acceptedDelay,
          let owner = number("pid").flatMap({ pid_t(exactly: $0) })
    else { return nil }
    return ResumeReport(owner: owner, time: time, program: program(from: pairs))
}

/// What comes before the signature, if it was signed with the token.
private func provenBody(of payload: [UInt8], token: String) -> String? {
    guard let text = String(bytes: payload, encoding: .utf8), let mark = text.range(of: ":mac=", options: .backwards)
    else { return nil }
    let body = String(text[..<mark.lowerBound])
    let signature = SHA256.hash(data: Data("\(body):\(token)".utf8)).map { String(format: "%02x", $0) }.joined()
    return text[mark.upperBound...] == signature ? body : nil
}

private struct Pair {
    let key: Substring
    let value: Substring
    let isWellFormed: Bool

    init(_ text: Substring) {
        let parts = text.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        key = parts[0]
        value = parts.count > 1 ? parts[1] : ""
        isWellFormed = parts.count > 1 && text.wholeMatch(of: /[a-z]+=[A-Za-z0-9_.,+\/=\-]*/) != nil
    }
}

private func positiveNumber(_ text: Substring) -> Int? {
    text.wholeMatch(of: /[1-9][0-9]*/) == nil ? nil : Int(text)
}

/// Nil when a rule is broken, and also when the program asks for its record to be cleared.
private func program(from pairs: [Pair]) -> ResumableProgram? {
    let values = Dictionary(pairs.map { ($0.key, $0.value) }) { first, _ in first }
    guard values.count == pairs.count, pairs.allSatisfy(\.isWellFormed), values["clear"] == nil,
          (values["need"]?.split(separator: ",", omittingEmptySubsequences: false) ?? []).allSatisfy(knownKeys.contains),
          let argv = values["argv"], let arguments = decodedList(argv), let name = arguments.first, isProgram(name)
    else { return nil }
    guard let cwd = values["cwd"] else { return ResumableProgram(arguments: arguments, folder: nil) }
    guard let folder = decoded(cwd), folder.hasPrefix("/") else { return nil }
    return ResumableProgram(arguments: arguments, folder: folder)
}

private func isProgram(_ name: String) -> Bool {
    name.hasPrefix("/") || !name.isEmpty && !name.contains("/") && !name.hasPrefix("-")
}

private func decodedList(_ list: Substring) -> [String]? {
    let elements = list.split(separator: ",", omittingEmptySubsequences: false).map(decoded)
    return elements.contains(nil) ? nil : elements.compactMap(\.self)
}

/// Base64, with or without the padding at the end, of a text without control characters.
private func decoded(_ element: Substring) -> String? {
    let padding = element.contains("=") ? "" : String(repeating: "=", count: (4 - element.count % 4) % 4)
    guard let bytes = Data(base64Encoded: element + padding), let text = String(data: bytes, encoding: .utf8),
          !text.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
    else { return nil }
    return text
}
