import CryptoKit
import KiroshiCore
import XCTest
@testable import KiroshiSystem

/// The signed examples come from the specification: https://www.superlogical.com/rex/docs/build/program-resume
final class ResumeReportTests: XCTestCase {
    private static let token = "dummy-token-replace-me"
    private static let time = 1_795_543_200
    private static let nvim = "argv=bnZpbQ==,LVM=,L2hvbWUvdXNlci8ubG9jYWwvc3RhdGUvbnZpbS9zZXNzaW9ucy84ZjJjMWQudmlt"
    private static let nvimMac = "9dbb99bfb856749a87563839d7ce9062818d78cf25909db93f309e0cd3b1909b"

    private func read(_ payload: String, token: String = token, secondsLater: Int = 0) -> ResumeReport? {
        resumeReport(
            payload: Array(payload.utf8), token: token, now: Date(timeIntervalSince1970: TimeInterval(Self.time + secondsLater))
        )
    }

    private func signed(_ body: String) -> String {
        let digest = SHA256.hash(data: Data("\(body):\(Self.token)".utf8))
        return "\(body):mac=" + digest.map { String(format: "%02x", $0) }.joined()
    }

    private func read(keys: String) -> ResumeReport? {
        read(signed("pid=74877:time=\(Self.time):\(keys)"))
    }

    private func report(_ arguments: [String], folder: String? = nil) -> ResumeReport {
        ResumeReport(owner: 74877, time: Self.time, program: ResumableProgram(arguments: arguments, folder: folder))
    }

    private let nothing = ResumeReport(owner: 74877, time: time, program: nil)

    func testExamplesOfTheSpecification() {
        XCTAssertEqual(
            read("pid=74877:time=1795543200:\(Self.nvim):mac=\(Self.nvimMac)"),
            report(["nvim", "-S", "/home/user/.local/state/nvim/sessions/8f2c1d.vim"])
        )
        XCTAssertEqual(
            read("pid=74877:time=1795543200:clear=1:mac=c30603369f98fef581a4098be889175b0c74f0641e49f8b25f4326cb38f97c93"),
            nothing
        )
        XCTAssertEqual(
            read("pid=74877:time=1795543200:argv=bGF6eWdpdA==:cwd=L2hvbWUvdXNlci9zcmMvcHJvamVjdA==:mac=35cb909805c380336efd3689a125acc774a9dec8422a1d21492ebec06ca758e1"),
            report(["lazygit"], folder: "/home/user/src/project")
        )
        XCTAssertEqual(
            read("pid=90412:time=1795543200:argv=cmVzdW1lLXdyYXA=,c3No,ZGV2Ym94:mac=e76149d0ba54a83570ffab0583867dacdfa23928ba9d18604f0badea88b62b65")?.program?.arguments,
            ["resume-wrap", "ssh", "devbox"]
        )
    }

    /// The text of a file or of another machine: whoever wrote it does not know the token.
    func testReportsThatProveNothingAreIgnored() {
        let body = "pid=74877:time=1795543200:\(Self.nvim)"
        XCTAssertNil(read("\(body):mac=" + String(repeating: "0", count: 64)))
        XCTAssertNil(read("\(body):mac=\(Self.nvimMac)", token: "outro-token-qualquer-aqui"))
        XCTAssertNil(read("\(body):mac=\(Self.nvimMac.uppercased())"))
        XCTAssertNil(read("\(body)x:mac=\(Self.nvimMac)"))
        XCTAssertNil(read("mac=\(Self.nvimMac):\(body)"))
        for payload in [body, "?", "", ":mac="] { XCTAssertNil(read(payload), payload) }
    }

    func testOldReportsAreIgnored() {
        let payload = "pid=74877:time=1795543200:\(Self.nvim):mac=\(Self.nvimMac)"
        for seconds in [-60, 60] { XCTAssertNotNil(read(payload, secondsLater: seconds), "\(seconds)") }
        for seconds in [-61, 61] { XCTAssertNil(read(payload, secondsLater: seconds), "\(seconds)") }
        for time in ["", ":time=", ":time=0", ":time=99999999999999999999", ":time=+1795543200"] {
            XCTAssertNil(read(signed("pid=74877\(time):\(Self.nvim)")), time)
        }
    }

    /// Nobody to take a record from.
    func testReportsWithoutAnOwnerAreIgnored() {
        for pid in ["", "pid=0:", "pid=-1:", "pid=99999999999:", "pid=x:"] {
            XCTAssertNil(read(signed("\(pid)time=1795543200:clear=1")), pid)
        }
    }

    /// The program did change its mind, so what it had asked before no longer stands.
    func testReportsThatBreakARuleLeaveNothingToResume() {
        let broken = [
            "argv=Li9ydW4uc2g=", "argv=bnZpbQ==:clear=1", "argv=bnZpbQ==:cwd=cHJvamVjdA==", "argv=bnZpbQ==:need=later",
            "argv=bnZpbQ==:argv=bnZpbQ==", "argv=", "argv=,bnZpbQ==", "argv=bnZpbQ=", "argv=bnZpb", "argv=bn_pbQ==",
            "argv=LVM=", "argv=bnZpbQ==,YQpi", "argv=bnZpbQ==,woU=", "argv=bnZpbQ==,/w==", "clear=2", "cwd=L3A=", "argv",
            "ARGV=bnZpbQ==", "argv=bnZpbQ==:", "argv=bnZpbQ==:x=a b",
        ]
        for keys in broken { XCTAssertEqual(read(keys: keys), nothing, keys) }
    }

    func testWhatIsAllowed() {
        XCTAssertEqual(read(keys: "argv=bnZpbQ,,LVM"), report(["nvim", "", "-S"]), "o preenchimento do base64 é opcional")
        XCTAssertEqual(read(keys: "argv=bnZpbQ==:novidade=1"), report(["nvim"]), "chave desconhecida não conta")
        XCTAssertEqual(read(keys: "argv=bnZpbQ==:cwd=L3A=:need=argv,cwd"), report(["nvim"], folder: "/p"))
        XCTAssertEqual(read(keys: "argv=bnZpbQ==,JChyZWJvb3Qp"), report(["nvim", "$(reboot)"]))
        let many = Array(repeating: "YQ==", count: 64).joined(separator: ",")
        XCTAssertEqual(read(keys: "argv=\(many)")?.program?.arguments.count, 64)
    }
}
