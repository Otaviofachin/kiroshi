import KiroshiCore
import XCTest
@testable import KiroshiSystem

final class StateStoreTests: XCTestCase {
    private let moment = Date(timeIntervalSince1970: 1_798_300_800)

    func testSavedDeskComesBackIdentical() throws {
        let store = try makeStore()
        let desk = sampleDesk()
        try store.save(desk)
        XCTAssertEqual(store.load(now: moment), .desk(desk))
    }

    func testMissingFileIsAnEmptyDesk() throws {
        XCTAssertEqual(try makeStore().load(now: moment), .empty)
    }

    func testCorruptedFileIsKeptAside() throws {
        let store = try makeStore()
        try write("{\"version\": 1, \"desk\": {", to: store.file)

        let savedAs = try XCTUnwrap(unreadableCopy(store.load(now: moment)))
        XCTAssertTrue(savedAs.lastPathComponent.hasPrefix("state-corrompido-"))
        XCTAssertEqual(try String(contentsOf: savedAs, encoding: .utf8), "{\"version\": 1, \"desk\": {")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.file.path))
    }

    func testTwoCorruptedFilesInTheSameSecondAreBothKept() throws {
        let store = try makeStore()
        try write("um", to: store.file)
        let first = try XCTUnwrap(unreadableCopy(store.load(now: moment)))
        try write("dois", to: store.file)
        let second = try XCTUnwrap(unreadableCopy(store.load(now: moment)))

        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "um")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "dois")
    }

    func testFileFromANewerVersionIsKeptAside() throws {
        let store = try makeStore()
        try store.save(sampleDesk())
        let newer = try String(contentsOf: store.file, encoding: .utf8).replacingOccurrences(of: "\"version\":1", with: "\"version\":2")
        XCTAssertTrue(newer.contains("\"version\":2"))
        try write(newer, to: store.file)

        let savedAs = try XCTUnwrap(unreadableCopy(store.load(now: moment)))
        XCTAssertEqual(try String(contentsOf: savedAs, encoding: .utf8), newer)
    }

    /// A desk saved before programs could ask to be brought back must not be taken as corrupted.
    func testAFileWithoutProgramsStillOpens() throws {
        let store = try makeStore()
        var desk = sampleDesk()
        try store.save(desk)
        let saved = try String(contentsOf: store.file, encoding: .utf8)
        // The keys come in any order, so it may be the first or the last one.
        let program = try XCTUnwrap(saved.range(of: #","program":\{[^}]*\}|"program":\{[^}]*\},"#, options: .regularExpression))
        try write(saved.replacingCharacters(in: program, with: ""), to: store.file)
        desk.panes[1].program = nil
        XCTAssertEqual(store.load(now: moment), .desk(desk))
    }

    func testOnlyTheUserCanReadTheFile() throws {
        let store = try makeStore()
        try store.save(sampleDesk())
        try store.save(sampleDesk())
        let permissions = try FileManager.default.attributesOfItem(atPath: store.file.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
    }

    func testFailedSaveKeepsThePreviousFile() throws {
        let store = try makeStore()
        try store.save(sampleDesk())
        let folder = store.file.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }

        XCTAssertThrowsError(try store.save(Desk(lastFolder: "/outra")))
        XCTAssertEqual(store.load(now: moment), .desk(sampleDesk()))
    }

    // MARK: Helpers

    private func makeStore() throws -> StateStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: "kiroshi-estado-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return StateStore(file: folder.appending(path: "Kiroshi/state.json"))
    }

    private func write(_ contents: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: file, atomically: true, encoding: .utf8)
    }

    private func unreadableCopy(_ state: LoadedState) -> URL? {
        guard case .unreadable(let savedAs) = state else { return nil }
        return savedAs
    }

    private let group = PaneGroup(name: "Loja ção")
    private let neighbourID = UUID()
    private let paneID = UUID()

    private func sampleDesk() -> Desk {
        let expansion = Expansion(
            originalSize: CGSize(width: 400, height: 300),
            moves: [neighbourID: .init(from: CGPoint(x: 1, y: 2), to: CGPoint(x: 3, y: 4))]
        )
        let frame = CGRect(x: 10.5, y: -20, width: 500, height: 400)
        return Desk(
            panes: [
                Pane(id: paneID, title: "Front", folder: "/a", groupID: group.id, frame: frame, lastUsed: 2, expansion: expansion, resume: .command("npm run dev")),
                Pane(id: neighbourID, title: "Claude", folder: "/b", frame: frame, resume: .conversation(id: nil), program: ResumableProgram(arguments: ["codex", "resume", "0199"], folder: "/b")),
            ],
            groups: [group],
            shortcuts: [Shortcut(id: paneID, name: "Claude", command: "claude")],
            closedPanes: [Pane(id: group.id, title: "Antigo", folder: "/c", frame: frame)],
            camera: Camera(origin: CGPoint(x: 5, y: 6), zoom: 0.72),
            theme: .light,
            lastFolder: "/a",
            useCounter: 2
        )
    }
}
