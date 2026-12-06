import XCTest
@testable import MacVeyraCore

final class DiagnosticTests: XCTestCase {
    func testIndexingParserKeepsVolumeAndUnknownState() {
        let result = SpotlightIndex.parse("""
        /:
            Indexing enabled.
        /Volumes/Test Disk:
            Indexing disabled.
        /Volumes/Unavailable:
            Error: unknown indexing state.
        """)
        XCTAssertEqual(result.map(\.path), ["/", "/Volumes/Test Disk", "/Volumes/Unavailable"])
        XCTAssertEqual(result.map(\.state), [.enabled, .disabled, .unknown])
        XCTAssertTrue(SpotlightIndex.parse("Error: no volumes").isEmpty)
    }

    func testIncidentExportIncludesOnlyRecentCountsAndDates() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        let result = IncidentSummary(files: [
            ("private-user-app.crash", now),
            ("private-user-other.crash", now.addingTimeInterval(-100)),
            ("panic-full.ips", now),
            ("private-name.ips", now),
            ("hang.spin", now),
            ("old.crash", now.addingTimeInterval(-1000)),
            ("unrelated.txt", now),
        ], endingAt: now, since: now.addingTimeInterval(-500), locationsRead: 1, locationsUnavailable: 1)
        XCTAssertEqual(result.groups.first { $0.kind == .crash }?.count, 2)
        XCTAssertEqual(result.groups.first { $0.kind == .crash }?.newest, now)
        XCTAssertEqual(result.groups.first { $0.kind == .possiblePanic }?.count, 1)
        XCTAssertEqual(result.groups.first { $0.kind == .unresponsive }?.count, 1)
        XCTAssertEqual(result.groups.first { $0.kind == .ipsReport }?.count, 1)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(result), as: UTF8.self).contains("private"))
    }

    func testCleanupPreviewReadsRegularFilesAndLeavesEveryItemIntact() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let caches = root.appendingPathComponent("Caches")
        let directory = caches.appendingPathComponent("example", isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let a = directory.appendingPathComponent("a")
        let b = directory.appendingPathComponent("b")
        let outside = root.appendingPathComponent("outside")
        try Data(repeating: 1, count: 4).write(to: a)
        try Data(repeating: 1, count: 20).write(to: b)
        try Data(repeating: 1, count: 50).write(to: outside)
        let link = directory.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)

        let scanner = CleanupPreviewScanner(cacheRoot: caches)
        let result = try scanner.scan(directory: directory)
        XCTAssertEqual(result.items.map(\.relativePath), ["b", "a"])
        XCTAssertEqual(result.items.map(\.logicalBytes), [20, 4])
        XCTAssertTrue(fm.fileExists(atPath: a.path))
        XCTAssertTrue(fm.fileExists(atPath: b.path))
        XCTAssertTrue(fm.fileExists(atPath: outside.path))
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: link.path), outside.path)
        XCTAssertThrowsError(try scanner.scan(directory: root))
        XCTAssertThrowsError(try scanner.scan(directory: caches))
    }
}
