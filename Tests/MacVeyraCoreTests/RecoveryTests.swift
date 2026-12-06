import XCTest
@testable import MacVeyraCore

final class RecoveryTests: XCTestCase {
    var dir: URL!
    var journal: TransactionJournal!
    let validator = OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester", resolveSymlinks: { $0 }))

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("mv-tests-\(UUID().uuidString)")
        journal = try TransactionJournal(directory: dir)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func makeBackend() -> InMemoryBackend {
        InMemoryBackend(disabledServices: ["system/com.apple.analyticsd": false],
                        existingServices: ["system/com.apple.analyticsd", "user/com.apple.tipsd", "system/com.apple.sip.locked"],
                        preferences: ["user|com.apple.dock|show-recents": .bool(true)],
                        files: ["/Users/tester/Library/Caches/com.example"])
    }

    func planner(_ backend: InMemoryBackend, sip: Bool? = true, macOS: MacOSVersion = MacOSVersion(26, 1)) -> OperationPlanner {
        OperationPlanner(validator: validator, context: SystemContext(macOS: macOS, sipEnabled: sip))
    }

    let showRecents = PreferenceTarget(domain: "com.apple.dock", key: "show-recents")
    let missingKey = PreferenceTarget(domain: "com.apple.dock", key: "autohide-delay")

    func testApplyVerifyAndRestorePreservesAbsentValues() throws {
        let b = makeBackend()
        let plan = planner(b).plan(title: "t", requests: [
            (operation: .disableService(label: "com.apple.analyticsd", domain: .system), risk: .low, service: nil),
            (operation: .setPreference(showRecents, .bool(false)), risk: .low, service: nil),
            (operation: .setPreference(missingKey, .double(0)), risk: .low, service: nil),
            (operation: .quarantine(path: "/Users/tester/Library/Caches/com.example"), risk: .low, service: nil),
        ], backend: b)
        XCTAssertEqual(plan.executable.count, 4)
        let exec = OperationExecutor(backend: b, journal: journal, validator: validator)
        let report = try exec.apply(plan)
        XCTAssertEqual(report.verified, 4)
        XCTAssertEqual(report.transaction.state, .committed)
        XCTAssertEqual(try b.isServiceDisabled(label: "com.apple.analyticsd", domain: .system), true)
        XCTAssertEqual(try b.readPreference(missingKey), .double(0))

        try exec.restore(transactionID: report.transaction.id)
        XCTAssertEqual(try b.isServiceDisabled(label: "com.apple.analyticsd", domain: .system), false)
        XCTAssertEqual(try b.readPreference(showRecents), .bool(true))
        // A chave inexistente volta a não existir, em vez de virar 0 ou false.
        XCTAssertEqual(try b.readPreference(missingKey), .absent)
        XCTAssertTrue(b.fileExists(atPath: "/Users/tester/Library/Caches/com.example"))
        let restored = try journal.load(report.transaction.id)
        XCTAssertTrue(restored.entries.allSatisfy { $0.status == .restored })
    }

    func testIdempotentPlanSkipsAppliedItems() throws {
        let b = makeBackend()
        b.disabledServices["system/com.apple.analyticsd"] = true
        let plan = planner(b).plan(title: "t", requests: [
            (operation: .disableService(label: "com.apple.analyticsd", domain: .system), risk: .low, service: nil),
            (operation: .setPreference(showRecents, .bool(true)), risk: .low, service: nil),
        ], backend: b)
        XCTAssertTrue(plan.executable.isEmpty)
        XCTAssertEqual(plan.skipped.count, 2)
    }

    func testFailureRollsBackAppliedSteps() throws {
        let b = makeBackend()
        b.failingSubjects = ["pref:user:com.apple.dock:autohide-delay"]
        let plan = planner(b).plan(title: "t", requests: [
            (operation: .setPreference(showRecents, .bool(false)), risk: .low, service: nil),
            (operation: .setPreference(missingKey, .double(0)), risk: .low, service: nil),
        ], backend: b)
        let report = try OperationExecutor(backend: b, journal: journal, validator: validator).apply(plan)
        XCTAssertTrue(report.rolledBack)
        XCTAssertEqual(try b.readPreference(showRecents), .bool(true))
    }

    func testVerificationCatchesSelfReenablingService() throws {
        let b = makeBackend()
        b.selfReenablingServices = ["com.apple.analyticsd"]
        let plan = planner(b).plan(title: "t", requests: [
            (operation: .disableService(label: "com.apple.analyticsd", domain: .system), risk: .low, service: nil),
        ], backend: b)
        let report = try OperationExecutor(backend: b, journal: journal, validator: validator)
            .apply(plan, policy: .continueOnFailure)
        XCTAssertEqual(report.failed.count, 1)
    }

    func testBlocksSIPServicesPrivilegeMissingAndConflicts() throws {
        let b = makeBackend()
        b.privileged = false
        let sipService = ServiceEntry(id: "svc.com.apple.sip.locked", label: "com.apple.sip.locked", category: "misc",
                                      risk: .medium, requiresSIPDisabled: true, minimumMacOS: nil, autoProfilesAllowed: true)
        let plan = planner(b).plan(title: "t", requests: [
            (operation: .disableService(label: "com.apple.sip.locked", domain: .system), risk: .medium, service: sipService),
            (operation: .disableService(label: "com.apple.analyticsd", domain: .system), risk: .low, service: nil),
            (operation: .disableService(label: "com.apple.nonexistent", domain: .user), risk: .low, service: nil),
            (operation: .setPreference(showRecents, .bool(false)), risk: .low, service: nil),
            (operation: .setPreference(showRecents, .bool(true)), risk: .low, service: nil),
        ], backend: b)
        let reasons = plan.blocked.compactMap { step -> BlockReason? in
            if case .blocked(let r) = step.disposition { return r } else { return nil }
        }
        XCTAssertTrue(reasons.contains(.requiresSIPDisabled))
        XCTAssertTrue(reasons.contains(.requiresPrivilege))
        XCTAssertTrue(reasons.contains(.serviceMissing))
        XCTAssertTrue(reasons.contains { if case .conflict = $0 { return true } else { return false } })
        XCTAssertEqual(plan.executable.count, 1)
    }

    func testUnvalidatedMacOSBlocksHighRisk() {
        let b = makeBackend()
        let plan = planner(b, macOS: MacOSVersion(99, 0)).plan(title: "t", requests: [
            (operation: .disableService(label: "com.apple.analyticsd", domain: .system), risk: .high, service: nil),
            (operation: .setPreference(showRecents, .bool(false)), risk: .low, service: nil),
        ], backend: b)
        XCTAssertEqual(plan.blocked.count, 1)
        XCTAssertEqual(plan.executable.count, 1)
    }

    func testInterruptedTransactionIsDetectedAndRecovered() throws {
        let b = makeBackend()
        // Simula queda: entrada aplicada, transação ainda aberta.
        _ = try b.perform(.setPreference(showRecents, .bool(false)))
        var tx = ChangeTransaction(kind: .apply, title: "interrompida")
        tx.entries = [JournalEntry(operation: .setPreference(showRecents, .bool(false)),
                                   prior: .preference(.bool(true)), status: .pending)]
        try journal.save(tx)
        XCTAssertEqual(journal.incompleteTransactions().map(\.id), [tx.id])
        let exec = OperationExecutor(backend: b, journal: journal, validator: validator)
        let report = try exec.recoverInterrupted(tx.id)
        XCTAssertEqual(report.transaction.state, .rolledBack)
        XCTAssertEqual(try b.readPreference(showRecents), .bool(true))
        XCTAssertTrue(journal.incompleteTransactions().isEmpty)
    }

    func testCorruptJournalFileIsReportedNotFatal() throws {
        try Data("{".utf8).write(to: dir.appendingPathComponent("broken.json"))
        let r = journal.all()
        XCTAssertEqual(r.unreadable.count, 1)
    }

    func testCancellationRollsBack() throws {
        let b = makeBackend()
        let plan = planner(b).plan(title: "t", requests: [
            (operation: .setPreference(showRecents, .bool(false)), risk: .low, service: nil),
            (operation: .setPreference(missingKey, .double(0)), risk: .low, service: nil),
        ], backend: b)
        var calls = 0
        let report = try OperationExecutor(backend: b, journal: journal, validator: validator)
            .apply(plan, isCancelled: { calls += 1; return calls > 1 })
        XCTAssertTrue(report.rolledBack)
        XCTAssertEqual(try b.readPreference(showRecents), .bool(true))
        XCTAssertEqual(try b.readPreference(missingKey), .absent)
    }
}
