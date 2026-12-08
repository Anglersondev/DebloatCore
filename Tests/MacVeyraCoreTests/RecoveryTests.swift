import XCTest
@testable import MacVeyraCore

final class RecoveryTests: XCTestCase {
    var dir: URL!
    var journal: TransactionJournal!
    let validator = OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester", resolveSymlinks: { $0 }))

    func testApplicationQuarantineCanBeRestoredFromHistory() throws {
        let path = "/Users/tester/Applications/Example.app"
        let identity = ApplicationIdentity(bundleIdentifier: "org.example.App", device: 1, inode: 3,
                                           changeTimeSeconds: 40, changeTimeNanoseconds: 0)
        let backend = InMemoryBackend(files: [path])
        let operation = SystemOperation.quarantineApplication(path: path, identity: identity)
        let plan = planner(backend).plan(title: "Example", requests: [(operation, .medium, nil)], backend: backend)
        XCTAssertEqual(plan.executable.map(\.operation), [operation])

        let executor = OperationExecutor(backend: backend, journal: journal, validator: validator)
        let report = try executor.apply(plan)
        XCTAssertEqual(report.verified, 1)
        XCTAssertFalse(backend.fileExists(atPath: path))
        XCTAssertEqual(try journal.load(report.transaction.id).restorableEntries.count, 1)
        let restored = try executor.restore(transactionID: report.transaction.id)
        XCTAssertEqual(restored.verified, 1)
        XCTAssertTrue(backend.fileExists(atPath: path))
    }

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
        XCTAssertEqual(reasons.filter { if case .conflict = $0 { return true } else { return false } }.count, 2)
        XCTAssertTrue(plan.executable.isEmpty)
    }

    func testSIPServicesUnlockOnlyWhenSIPIsConfirmedOff() {
        let b = InMemoryBackend(disabledServices: ["user/com.apple.sip.agent": false],
                                existingServices: ["user/com.apple.sip.agent"])
        let sipService = ServiceEntry(id: "svc.com.apple.sip.agent", label: "com.apple.sip.agent", category: "misc",
                                      risk: .medium, requiresSIPDisabled: true, minimumMacOS: nil, autoProfilesAllowed: true)
        let request = [(operation: SystemOperation.disableService(label: "com.apple.sip.agent", domain: .user),
                        risk: RiskLevel.medium, service: Optional(sipService))]
        for sip in [true, nil] as [Bool?] {
            let plan = planner(b, sip: sip).plan(title: "t", requests: request, backend: b)
            XCTAssertTrue(plan.executable.isEmpty, "SIP \(String(describing: sip)) deveria bloquear")
        }
        let off = planner(b, sip: false).plan(title: "t", requests: request, backend: b)
        XCTAssertEqual(off.executable.count, 1)
    }

    func testSIPGuideNeverRunsAndShowsRecoveryCommand() {
        XCTAssertEqual(SIPGuide.recoveryCommand(.disable), "csrutil disable")
        XCTAssertEqual(SIPGuide.recoveryCommand(.enable), "csrutil enable")
        for d in SIPGuide.Direction.allCases {
            XCTAssertTrue(SIPGuide.steps(d).contains { $0.ptBR.contains(SIPGuide.recoveryCommand(d)) && $0.en.contains(SIPGuide.recoveryCommand(d)) })
        }
        XCTAssertFalse(SIPGuide.risks.isEmpty)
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

    func testStalePreviewDoesNotWriteOrRestoreAnUnrelatedValue() throws {
        let b = makeBackend()
        let op = SystemOperation.setPreference(showRecents, .bool(false))
        let plan = planner(b).plan(title: "prévia", requests: [(op, .low, nil)], backend: b)
        _ = try b.perform(.setPreference(showRecents, .string("mudou após a prévia")))
        let report = try OperationExecutor(backend: b, journal: journal, validator: validator).apply(plan)
        XCTAssertEqual(report.failed.count, 1)
        XCTAssertEqual(b.performed.count, 1)
        XCTAssertEqual(try b.readPreference(showRecents), .string("mudou após a prévia"))
    }

    func testRestorePreservesAnEditMadeAfterApply() throws {
        let b = makeBackend()
        let op = SystemOperation.setPreference(showRecents, .bool(false))
        let plan = planner(b).plan(title: "prévia", requests: [(op, .low, nil)], backend: b)
        let exec = OperationExecutor(backend: b, journal: journal, validator: validator)
        let first = try exec.apply(plan)
        _ = try b.perform(.setPreference(showRecents, .string("edição externa")))
        let restored = try exec.restore(transactionID: first.transaction.id)
        XCTAssertEqual(restored.failed.count, 1)
        XCTAssertEqual(try b.readPreference(showRecents), .string("edição externa"))
        XCTAssertEqual(try journal.load(first.transaction.id).restorableEntries.count, 1)
    }

    func testInterruptedQuarantineHasAnIDBeforeMoving() throws {
        let b = makeBackend()
        let path = "/Users/tester/Library/Caches/com.example"
        var tx = ChangeTransaction(kind: .apply, title: "quarentena interrompida")
        var entry = JournalEntry(operation: .quarantine(path: path), prior: .file(existed: true))
        entry.quarantineEntryID = entry.id.uuidString
        entry.attempted = true
        tx.entries = [entry]
        try journal.save(tx)
        _ = try b.perform(entry.operation, quarantineEntryID: entry.quarantineEntryID)
        let report = try OperationExecutor(backend: b, journal: journal, validator: validator).recoverInterrupted(tx.id)
        XCTAssertTrue(report.rolledBack)
        XCTAssertTrue(b.fileExists(atPath: path))
        XCTAssertTrue(b.quarantine.isEmpty)
    }

    func testIncompleteRollbackRemainsInRecoveryQueue() throws {
        let b = makeBackend()
        var tx = ChangeTransaction(kind: .apply, title: "transação interrompida")
        let op = SystemOperation.setPreference(showRecents, .bool(false))
        _ = try b.perform(op)
        tx.entries = [JournalEntry(operation: op, prior: .preference(.bool(true)), status: .verified)]
        try journal.save(tx)
        b.failingSubjects = [op.subjectKey]
        let executor = OperationExecutor(backend: b, journal: journal, validator: validator)
        let first = try executor.recoverInterrupted(tx.id)
        XCTAssertEqual(first.transaction.state, .recoveryNeeded)
        XCTAssertEqual(journal.incompleteTransactions().map(\.id), [tx.id])
        b.failingSubjects.removeAll()
        XCTAssertTrue(try executor.recoverInterrupted(tx.id).rolledBack)
    }

    func testSecondJournalCannotMutateWhileTheFirstHoldsTheLock() throws {
        let second = try TransactionJournal(directory: dir)
        try journal.withExclusiveOperation {
            XCTAssertThrowsError(try second.withExclusiveOperation { XCTFail("segundo escritor aceito") })
        }
        XCTAssertNoThrow(try second.withExclusiveOperation {})
    }

    func testNewApplyWaitsForInterruptedRecovery() throws {
        let backend = makeBackend()
        let operation = SystemOperation.setPreference(showRecents, .bool(false))
        let plan = planner(backend).plan(title: "nova prévia", requests: [(operation, .low, nil)], backend: backend)
        let interrupted = ChangeTransaction(kind: .apply, title: "interrompida")
        try journal.save(interrupted)
        let executor = OperationExecutor(backend: backend, journal: journal, validator: validator)
        XCTAssertThrowsError(try executor.apply(plan))
        XCTAssertTrue(backend.performed.isEmpty)
        XCTAssertTrue(try executor.recoverInterrupted(interrupted.id).rolledBack)
        XCTAssertEqual(try executor.apply(plan).verified, 1)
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
