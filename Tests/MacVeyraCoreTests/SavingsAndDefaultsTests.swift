import XCTest
@testable import MacVeyraCore

final class MemorySavingsTests: XCTestCase {
    private func snapshot(used: UInt64, services: [String: UInt64]? = [:], disabled: Set<String> = [],
                          uptime: TimeInterval = 1_200, apps: Set<String> = ["com.apple.Safari"]) -> SavingsSnapshot {
        SavingsSnapshot(date: Date(timeIntervalSince1970: 1_800_000_000), uptime: uptime, macOS: "27.3", physical: 16 << 30,
                        used: used, swapUsed: 0, pressure: "normal", processCount: 500, services: services,
                        disabled: disabled, openApps: apps)
    }

    func testCountsOnlyServicesTheDebloatReallyRemovedFromMemory() {
        let c = SavingsComparison(
            without: snapshot(used: 9 << 30, services: ["a": 100, "b": 200, "idle": 300, "stuck": 50, "old": 70], disabled: ["old"]),
            with: snapshot(used: 8 << 30, services: ["stuck": 60], disabled: ["a", "b", "stuck", "old"]))
        // "idle" saiu sozinho, "stuck" continua aberto e "old" já estava desligado antes.
        XCTAssertEqual(c.released.map(\.label), ["b", "a"])
        XCTAssertEqual(c.releasedTotal, 300)
        XCTAssertEqual(c.with.disabledStillRunning, ["stuck": 60])
        XCTAssertEqual(c.verdict, .saves)
        XCTAssertTrue(c.caveats.isEmpty)
    }

    func testSmallDifferencesAreNotReportedAsSavings() {
        let base: UInt64 = 8 << 30
        XCTAssertEqual(SavingsComparison(without: snapshot(used: base + (100 << 20)), with: snapshot(used: base)).verdict, .noRealDifference)
        XCTAssertEqual(SavingsComparison(without: snapshot(used: base), with: snapshot(used: base + (400 << 20))).verdict, .usesMore)
        // Com o Mac ocupado, a memória variou 1 GB durante a medição.
        var busy = snapshot(used: base + (700 << 20))
        busy.spread = 1 << 30
        XCTAssertEqual(SavingsComparison(without: busy, with: snapshot(used: base)).verdict, .noRealDifference)
    }

    func testWarnsWhenTheTwoMeasurementsAreNotComparable() {
        let c = SavingsComparison(without: snapshot(used: 1, uptime: 400_000, apps: ["x", "y"]), with: snapshot(used: 1, services: nil, uptime: 60, apps: ["x"]))
        XCTAssertEqual(c.caveats, [.differentApps(1), .justStarted, .differentUptime, .servicesNotMeasured])
        XCTAssertEqual(c.releasedTotal, 0)
    }

    func testRecordSurvivesARestart() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("m.json")
        XCTAssertEqual(SavingsRecord.load(from: url), SavingsRecord())
        let record = SavingsRecord(without: snapshot(used: 5, services: ["a": 1], disabled: ["b"]))
        try record.save(to: url)
        XCTAssertEqual(SavingsRecord.load(from: url), record)
    }

    func testReadsLaunchctlAndTopOutput() {
        let launchctl = """
        system = {
        \ttype = system
        \tservices = {
        \t\t       0      - \tcom.apple.idle
        \t\t     450      - \tcom.apple.runningboardd
        \t\t   70500   (pe) \tcom.apple.lskdd
        \t}
        \tattractive services = {
        \t\t     999      - \tcom.apple.other
        \t}
        }
        """
        XCTAssertEqual(ServiceMemoryParser.runningServices(launchctl), [450: "com.apple.runningboardd", 70500: "com.apple.lskdd"])
        let top = "Processes: 854 total\nPID    MEM  \n450    12M  \n1      28M+ \n85316  4880K\n9 1.5G\n10 N/A\n"
        XCTAssertEqual(ServiceMemoryParser.footprints(top), [450: 12 << 20, 1: 28 << 20, 85316: 4880 << 10, 9: 1_610_612_736])
    }

    func testEstimateCountsRunningServicesThePlanCanTurnOff() {
        let backend = InMemoryBackend(existingServices: ["user/a", "user/b", "system/c"], privileged: false)
        let planner = OperationPlanner(validator: OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester")),
                                       context: SystemContext(macOS: MacOSVersion(27, 3), sipEnabled: true))
        let plan = planner.plan(title: "p", requests: [
            (.disableService(label: "a", domain: .user), .low, nil),
            (.disableService(label: "b", domain: .user), .low, nil),
            (.disableService(label: "c", domain: .system), .low, nil),
        ], backend: backend)
        let estimate = SavingsEstimate(plan: plan, services: ["a": 10, "c": 99, "z": 5])
        XCTAssertEqual(estimate.running, 1)
        XCTAssertEqual(estimate.bytes, 10)
        XCTAssertEqual(estimate.blockedBytes, 99)
        XCTAssertEqual(estimate.alreadyOff, 0)
    }
}

final class FactoryDefaultsTests: XCTestCase {
    private let validator = OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester"))
    private var planner: OperationPlanner {
        OperationPlanner(validator: validator, context: SystemContext(macOS: MacOSVersion(27, 3), sipEnabled: true))
    }

    private func journal() throws -> TransactionJournal {
        try TransactionJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    func testRestoresAppleDefaultsWithoutAnyHistory() throws {
        let catalog = try Catalog.loadBundled()
        let user = "com.apple.weatherd", shipped = "com.apple.campo", on = "com.apple.tipsd", system = "com.apple.analyticsd"
        let backend = InMemoryBackend(
            disabledServices: ["user/\(user)": true, "user/\(shipped)": true, "system/\(system)": true,
                               "user/com.apple.symptomsd-diag": true, "user/com.example.mine": true],
            existingServices: ["user/\(user)", "user/\(shipped)", "user/\(on)", "system/\(system)",
                               "user/com.apple.symptomsd-diag", "user/com.example.mine"],
            preferences: ["user|com.apple.dock|show-recents": .bool(false), "user|com.apple.dock|mineffect": .string("suck")],
            privileged: false)
        backend.shippedDisabled = ["user/\(shipped)"]
        let request = FactoryDefaults.request(catalog: catalog, backend: backend)
        let recents = PreferenceTarget(domain: "com.apple.dock", key: "show-recents")
        // Fica como está: o que a Apple entrega desligado, serviços de terceiros e o valor escolhido pela pessoa.
        XCTAssertEqual(request.operations, [.enableService(label: user, domain: .user), .setPreference(recents, .absent)])
        XCTAssertEqual(request.systemServices, [system])
        XCTAssertEqual(request.systemCommand, "for s in com.apple.analyticsd; do sudo launchctl enable \"system/$s\"; done")

        let plan = planner.plan(title: "padrão", requests: request.operations.map { ($0, .low, nil) }, backend: backend)
        let j = try journal()
        let executor = OperationExecutor(backend: backend, journal: j, validator: validator)
        let report = try executor.apply(plan, policy: .continueOnFailure)
        XCTAssertEqual(report.verified, 2)
        XCTAssertTrue(FactoryDefaults.request(catalog: catalog, backend: backend).operations.isEmpty)
        // A volta ao padrão também pode ser desfeita.
        _ = try executor.restore(transactionID: report.transaction.id)
        XCTAssertEqual(backend.disabledServices["user/\(user)"], true)
        XCTAssertEqual(try backend.readPreference(recents), .bool(false))
    }

    func testKeepProfileStopsTurningItemsOffAfterDefaults() throws {
        let catalog = try Catalog.loadBundled()
        let backend = InMemoryBackend(existingServices: ["user/com.apple.weatherd", "user/com.apple.tipsd"])
        backend.extensions = ["x.y.ext": .default]
        let recents = PreferenceTarget(domain: "com.apple.dock", key: "show-recents")
        let j = try journal()
        let executor = OperationExecutor(backend: backend, journal: j, validator: validator)
        _ = try executor.apply(planner.plan(title: "perfil", requests: [
            (.disableService(label: "com.apple.weatherd", domain: .user), .low, nil),
            (.disableService(label: "com.apple.tipsd", domain: .user), .low, nil),
            (.setPreference(recents, .bool(false)), .low, nil),
            (.setExtension(id: "x.y.ext", election: .ignore), .low, nil),
        ], backend: backend))
        // O macOS já religou um serviço e desfez o ajuste sozinho.
        backend.disabledServices["user/com.apple.tipsd"] = false
        backend.preferences = [:]
        let request = FactoryDefaults.request(catalog: catalog, transactions: j.all().transactions, backend: backend)
        XCTAssertEqual(request.operations.count, 4)
        let plan = planner.plan(title: "padrão", requests: request.operations.map { ($0, .low, nil) }, backend: backend)
        XCTAssertEqual(plan.executable.count, 2)
        _ = try executor.apply(plan)
        XCTAssertEqual(backend.extensions["x.y.ext"], .default)
        let after = j.all().transactions
        XCTAssertTrue(ProfileGuard.desiredDisabled(from: after).isEmpty)
        XCTAssertTrue(ProfileGuard.desiredPreferences(from: after).isEmpty)
        XCTAssertTrue(FactoryDefaults.request(catalog: catalog, transactions: after, backend: backend).isEmpty)
    }

    func testOptionsAndUnsafeLabels() throws {
        let catalog = try Catalog.loadBundled()
        let backend = InMemoryBackend(disabledServices: ["user/com.apple.weatherd": true], existingServices: ["user/com.apple.weatherd"],
                                      preferences: ["user|com.apple.dock|show-recents": .bool(false)])
        XCTAssertEqual(FactoryDefaults.request(catalog: catalog, backend: backend, settings: false).operations.count, 1)
        XCTAssertEqual(FactoryDefaults.request(catalog: catalog, backend: backend, services: false).operations.count, 1)
        XCTAssertNil(FactoryDefaults.Request(operations: [], systemServices: ["a;rm", "$(x)"]).systemCommand)
    }
}

final class SourceReviewTests: XCTestCase {
    private func asset(_ type: String, size: Any?, present: Any? = true, key: String = "AssetType") -> [String: Any] {
        var meta: [String: Any] = [key: type]
        meta["_UnarchivedSize"] = size
        var out: [String: Any] = ["metadata": meta]
        out["isPresentOnDevice"] = present
        return out
    }

    func testModelInventoryNeverReportsAPartialOrMissingSizeAsZero() {
        let long = "com.apple.UnifiedAssetFramework.AssetType"
        let i = AIModelInventory(["SystemAssets": [asset("a", size: "100"), asset("a", size: 50, key: long), asset("b", size: nil),
                                                   asset("c", size: 9, present: false), asset("d", size: 9, present: nil)]])
        XCTAssertEqual(i.entry(for: "a"), .init(isPresent: true, bytes: 150))
        XCTAssertEqual(i.entry(for: "b"), .init(isPresent: true, bytes: nil))
        XCTAssertEqual(i.entry(for: "c"), .init(isPresent: false, bytes: 0))
        XCTAssertEqual(i.entry(for: "d"), .init(isPresent: nil, bytes: nil))
        XCTAssertEqual(AIModelInventory([:]).entry(for: "a"), .init(isPresent: nil, bytes: nil))
    }

    func testFolderComparison() {
        let c = FolderComparison(previous: ["a": 10, "b": 5, "gone": 3], current: ["a": 25, "b": 5, "n": 7])
        XCTAssertEqual(c.net, 19)
        XCTAssertEqual(c.changes, ["a": .delta(15), "n": .new])
        XCTAssertEqual(c.missing, ["gone"])
    }
}
