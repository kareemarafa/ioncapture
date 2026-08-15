import XCTest
@testable import IonCaptureCore

final class FilenameTemplateTests: XCTestCase {

    private let reference: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 8
        components.day = 15
        components.hour = 9
        components.minute = 5
        components.second = 7
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = TimeZone(identifier: "UTC")
        return components.date!
    }()

    private let utc = TimeZone(identifier: "UTC")!

    func testRendersDefaultTemplate() {
        let name = FilenameTemplate.render(
            FilenameTemplate.defaultTemplate, date: reference, timeZone: utc)
        XCTAssertEqual(name, "IonCapture 2026-08-15 at 09.05.07")
    }

    func testRendersAllTokensZeroPadded() {
        let name = FilenameTemplate.render(
            "%y|%m|%d|%H|%M|%S", date: reference, timeZone: utc)
        XCTAssertEqual(name, "2026|08|15|09|05|07")
    }

    func testLiteralTextPreserved() {
        let name = FilenameTemplate.render("shot-%y", date: reference, timeZone: utc)
        XCTAssertEqual(name, "shot-2026")
    }

    func testUnknownTokenLeftVerbatim() {
        let name = FilenameTemplate.render("a%zb", date: reference, timeZone: utc)
        XCTAssertEqual(name, "a%zb")
    }

    func testUnsafePathCharactersSanitized() {
        let name = FilenameTemplate.render("a/b:c", date: reference, timeZone: utc)
        XCTAssertFalse(name.contains("/"))
        XCTAssertFalse(name.contains(":"))
    }

    func testEmptyTemplateFallsBackToDefault() {
        let name = FilenameTemplate.render("", date: reference, timeZone: utc)
        XCTAssertEqual(name, "IonCapture 2026-08-15 at 09.05.07")
    }

    // MARK: - Collision handling

    func testUniqueURLNoCollision() {
        let dir = URL(fileURLWithPath: "/tmp/captures")
        let url = FilenameTemplate.uniqueURL(
            directory: dir, baseName: "shot", fileExtension: "png",
            fileExists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "shot.png")
    }

    func testUniqueURLAppendsCounterOnCollision() {
        let dir = URL(fileURLWithPath: "/tmp/captures")
        var existing: Set<String> = ["shot.png", "shot 2.png"]
        let url = FilenameTemplate.uniqueURL(
            directory: dir, baseName: "shot", fileExtension: "png",
            fileExists: { existing.contains($0.lastPathComponent) })
        XCTAssertEqual(url.lastPathComponent, "shot 3.png")
        existing.insert("shot 3.png")
        let next = FilenameTemplate.uniqueURL(
            directory: dir, baseName: "shot", fileExtension: "png",
            fileExists: { existing.contains($0.lastPathComponent) })
        XCTAssertEqual(next.lastPathComponent, "shot 4.png")
    }
}
