import XCTest
@testable import IonCaptureCore

final class CaptureFileSaverTests: XCTestCase {

    private var workDirectory: URL!

    override func setUpWithError() throws {
        workDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CaptureFileSaverTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: workDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDirectory)
    }

    private func makeSource(named name: String = "shot.png") throws -> URL {
        let url = workDirectory.appendingPathComponent(name)
        try Data("image-bytes".utf8).write(to: url)
        return url
    }

    func testSavesCopyKeepingNameAndContents() throws {
        let source = try makeSource()
        let destinationDir = workDirectory.appendingPathComponent("dest")

        let saved = try CaptureFileSaver.saveCopy(of: source, to: destinationDir)

        XCTAssertEqual(saved.lastPathComponent, "shot.png")
        XCTAssertEqual(saved.deletingLastPathComponent().path, destinationDir.path)
        XCTAssertEqual(try Data(contentsOf: saved), Data("image-bytes".utf8))
        // It is a copy: the original must survive.
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testCreatesMissingDestinationDirectory() throws {
        let source = try makeSource()
        let destinationDir = workDirectory
            .appendingPathComponent("a/b/c", isDirectory: true)

        let saved = try CaptureFileSaver.saveCopy(of: source, to: destinationDir)

        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.path))
    }

    func testAvoidsOverwritingExistingFile() throws {
        let source = try makeSource()
        let destinationDir = workDirectory.appendingPathComponent("dest")
        try FileManager.default.createDirectory(
            at: destinationDir, withIntermediateDirectories: true)
        let occupied = destinationDir.appendingPathComponent("shot.png")
        try Data("older".utf8).write(to: occupied)

        let saved = try CaptureFileSaver.saveCopy(of: source, to: destinationDir)

        XCTAssertNotEqual(saved.path, occupied.path)
        XCTAssertEqual(try Data(contentsOf: occupied), Data("older".utf8))
        XCTAssertEqual(try Data(contentsOf: saved), Data("image-bytes".utf8))
    }

    func testSavedCopyIsOwnerOnly() throws {
        let source = try makeSource()
        let saved = try CaptureFileSaver.saveCopy(
            of: source, to: workDirectory.appendingPathComponent("dest"))

        let attributes = try FileManager.default.attributesOfItem(atPath: saved.path)
        let permissions = attributes[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
    }

    func testMissingSourceThrows() {
        let missing = workDirectory.appendingPathComponent("nope.png")
        XCTAssertThrowsError(try CaptureFileSaver.saveCopy(
            of: missing, to: workDirectory.appendingPathComponent("dest")))
    }
}
