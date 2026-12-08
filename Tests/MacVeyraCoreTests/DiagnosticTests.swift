import XCTest
@testable import MacVeyraCore

final class DiagnosticTests: XCTestCase {
    func testCleanupPreviewKeepsOnlyLargestFilesAndHonorsTimeLimit() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? manager.removeItem(at: root) }
        let cache = root.appendingPathComponent("Cache")
        try manager.createDirectory(at: cache, withIntermediateDirectories: true)
        for size in 1...150 {
            try Data(repeating: 0, count: size).write(to: cache.appendingPathComponent("item-\(size)"))
        }
        try manager.createSymbolicLink(at: root.appendingPathComponent("Alias"), withDestinationURL: cache)

        let scanner = CleanupPreviewScanner(cacheRoot: root)
        XCTAssertEqual(try scanner.folders().map(\.lastPathComponent), ["Cache"])
        let results = try scanner.scan(directory: cache)
        XCTAssertEqual(results.items.count, 100)
        XCTAssertEqual(results.items.first?.logicalBytes, 150)
        XCTAssertEqual(results.items.last?.logicalBytes, 51)
        XCTAssertEqual(results.inspected, 150)
        let timedOut = try CleanupPreviewScanner(cacheRoot: root, timeLimit: .zero).scan(directory: cache)
        XCTAssertTrue(timedOut.reachedLimit)
        XCTAssertTrue(timedOut.items.isEmpty)
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: cache.path).count, 150)
    }

    func testLaunchdInventoryUsesDeclaredLabelAndProgram() throws {
        let data = try PropertyListSerialization.data(fromPropertyList: [
            "Label": "com.example.worker", "ProgramArguments": ["/usr/bin/true", "--unused"],
            "RunAtLoad": true, "KeepAlive": ["SuccessfulExit": false],
        ], format: .xml, options: 0)
        let item = try XCTUnwrap(LaunchdManifest.parse(data))
        XCTAssertEqual(item.label, "com.example.worker")
        XCTAssertEqual(item.executable, "/usr/bin/true")
        XCTAssertTrue(item.runAtLoad)
        XCTAssertEqual(item.keepAlive, .conditional)
    }

    func testLaunchdInventoryDoesNotResolveRelativePrograms() throws {
        let data = try PropertyListSerialization.data(fromPropertyList: [
            "Label": "com.example.worker", "Program": "relative/program", "ProgramArguments": ["/usr/bin/true"],
        ], format: .binary, options: 0)
        let item = try XCTUnwrap(LaunchdManifest.parse(data))
        XCTAssertNil(item.executable)
        XCTAssertEqual(item.keepAlive, .absent)
        XCTAssertNil(LaunchdManifest.parse(Data("inválido".utf8)))
    }

    func testLaunchdStateFallsBackToDeclaredDefault() throws {
        let data = try PropertyListSerialization.data(fromPropertyList: [
            "Label": "com.example.worker", "Program": "/usr/bin/true", "Disabled": true,
        ], format: .xml, options: 0)
        XCTAssertEqual(try XCTUnwrap(LaunchdManifest.parse(data)).disabledByDefault, true)
        // Sem override, vale o plist.
        XCTAssertEqual(LaunchdServiceState.effectiveDisabled(override: nil, declaredDefaults: [false]), false)
        XCTAssertEqual(LaunchdServiceState.effectiveDisabled(override: nil, declaredDefaults: [true]), true)
        // O override vence o plist.
        XCTAssertEqual(LaunchdServiceState.effectiveDisabled(override: false, declaredDefaults: [true]), false)
        // Plists divergentes ou ausentes: desconhecido.
        XCTAssertNil(LaunchdServiceState.effectiveDisabled(override: nil, declaredDefaults: [true, false]))
        XCTAssertNil(LaunchdServiceState.effectiveDisabled(override: nil, declaredDefaults: []))
    }

    func testBrowserHelperUsesParentBundleAndWebKitStaysUnassociated() {
        XCTAssertEqual(WorkloadClassifier.browser(
            executable: "/Applications/Google Chrome.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper",
            appBundle: "/Applications/Google Chrome.app"
        ), .chrome)
        XCTAssertEqual(WorkloadClassifier.browser(
            executable: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/WebContent",
            appBundle: nil
        ), .webKit)
        XCTAssertNil(WorkloadClassifier.browser(executable: "/tmp/Firefox", appBundle: nil))
    }

    func testDevelopmentToolsUseObservedExecutableWithoutProcessArguments() {
        XCTAssertEqual(WorkloadClassifier.developer(executable: "/bin/claude", appBundle: nil), .claudeCode)
        XCTAssertEqual(WorkloadClassifier.developer(executable: "/bin/python3.13", appBundle: nil), .python)
        XCTAssertEqual(WorkloadClassifier.developer(executable: "/Xcode.app/Contents/Developer/usr/bin/swift-frontend",
                                                   appBundle: "/Xcode.app"), .swift)
        XCTAssertNil(WorkloadClassifier.developer(executable: "/tmp/not-codex", appBundle: nil))
    }

    func testObservationKeepsMissingCountersAndFlagsPauses() throws {
        var run = ObservationRun(macOS: "26.4", build: "fixture", machine: "model")
        func sample(_ uptime: TimeInterval, cpu: Double?, swap: UInt64?) -> ObservationSample {
            .init(uptime: uptime, usedMemory: 10, swap: swap, memoryPressure: "warning", appFootprint: nil, appCPU: cpu)
        }
        XCTAssertTrue(run.append(sample(5, cpu: nil, swap: 10)))
        XCTAssertTrue(run.append(sample(10, cpu: 4, swap: 12)))
        XCTAssertFalse(run.append(sample(9, cpu: 100, swap: 12)))
        XCTAssertTrue(run.append(sample(12, cpu: 10, swap: 14)))
        XCTAssertTrue(run.append(sample(30, cpu: 500, swap: nil)))
        let summary = try XCTUnwrap(run.summary)
        XCTAssertFalse(summary.continuous)
        XCTAssertNil(summary.swapChangeBytes)
        XCTAssertNil(summary.peakAppFootprint)
        XCTAssertEqual(try XCTUnwrap(summary.meanAppCPU), 40.0 / 7.0, accuracy: 0.001)
        XCTAssertEqual(summary.pressureWarnings, 4)
        XCTAssertTrue(String(decoding: try run.report(), as: UTF8.self).contains("schemaVersion"))
    }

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
