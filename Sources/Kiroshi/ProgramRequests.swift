import Foundation
import KiroshiCore
import KiroshiSystem

/// The process behind a request to be brought back.
struct ProgramOwner: Hashable {
    let process: pid_t
    /// Another process may get the same number later.
    let start: Date
}

/// How the programs open in a terminal asked to be brought back. Several may be open: suspended, in the background or
/// inside one another.
struct ProgramRequests {
    private struct Request {
        let owner: ProgramOwner
        let program: ResumableProgram
    }

    /// Brought back by the app and not heard from yet.
    struct Returning {
        let program: ResumableProgram
        /// Known only once its command leaves it open. Until then it is what runs.
        var owner: ProgramOwner?
    }

    enum Command {
        case ordinary
        /// The user asked for it not to be kept.
        case hidden
        /// The app knows how to bring it back by itself.
        case conversation
    }

    /// The last one to speak comes last.
    private var requests: [Request] = []
    var returning: Returning?
    /// Processes that outlived the command that opened them.
    private var leftOpen: [ProgramOwner: Command] = [:]

    var owners: [ProgramOwner] { requests.map(\.owner) + [returning?.owner].compactMap(\.self) }

    /// The kind of command that opened a process. Nil while that command runs.
    func command(of owner: ProgramOwner) -> Command? {
        leftOpen[owner]
    }

    /// - Parameter line: from the shell down to a process.
    /// - Returns: the program to bring back. The outermost one opens again what was inside it.
    func inFront(_ isInFront: (ProgramOwner) -> Bool, line: (ProgramOwner) -> [ProgramOwner]) -> ResumableProgram? {
        if let returning, returning.owner.map(isInFront) ?? true { return returning.program }
        let candidates = requests.filter { isInFront($0.owner) }
        guard let last = candidates.last else { return nil }
        let outermost = line(last.owner).lazy.compactMap { owner in candidates.first { $0.owner == owner } }.first
        return (outermost ?? last).program
    }

    mutating func save(_ program: ResumableProgram?, of owner: ProgramOwner) {
        requests.removeAll { $0.owner == owner }
        if let program { requests.append(Request(owner: owner, program: program)) }
    }

    /// - Returns: the processes that the command that just ended left open.
    mutating func noteLeftOpen(_ open: [ProgramOwner], by command: Command) -> [ProgramOwner] {
        let new = open.filter { leftOpen[$0] == nil }
        for owner in new { leftOpen[owner] = command }
        return new
    }

    mutating func forgetEnded(isOpen: (ProgramOwner) -> Bool) {
        requests.removeAll { !isOpen($0.owner) }
        leftOpen = leftOpen.filter { isOpen($0.key) }
        if let owner = returning?.owner, !isOpen(owner) { returning = nil }
    }
}
