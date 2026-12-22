import XCTest
@testable import MacVeyraCore

final class ProfileGuardTests: XCTestCase {
    func testPreservesFSKitAndTranslationAcrossBuiltInProfilesAndReapply() throws {
        let protected = ["com.apple.filesystems.fskitd", "com.apple.fskit.fskit_agent",
                         "com.apple.fskit.fskit_helper", "com.apple.translationd"]
        let catalog = try Catalog.loadBundled()
        for label in protected {
            XCTAssertEqual(catalog.service(label: label)?.autoProfilesAllowed, false)
        }
        for profile in BuiltInProfiles.all(catalog) {
            XCTAssertTrue(Set(profile.disabledServices).isDisjoint(with: protected), profile.id)
        }
        let journal = try TransactionJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let backend = InMemoryBackend(existingServices: Set(protected.map { "user/" + $0 }))
        let validator = OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester"))
        let planner = OperationPlanner(validator: validator, context: SystemContext(macOS: MacOSVersion(27, 3), sipEnabled: true))
        let executor = OperationExecutor(backend: backend, journal: journal, validator: validator)
        let requests = protected.map { (SystemOperation.disableService(label: $0, domain: .user), RiskLevel.medium, catalog.service(label: $0)) }
        _ = try executor.apply(planner.plan(title: "Historical profile", requests: requests, backend: backend))
        let transactions = journal.all().transactions
        XCTAssertEqual(Set(ProfileGuard.desiredDisabled(from: transactions).map(\.label)), Set(protected))
        for label in protected { backend.disabledServices["user/" + label] = false }
        XCTAssertTrue(ProfileGuard.plan(transactions: transactions, catalog: catalog, planner: planner, backend: backend).steps.isEmpty)
    }

    func testCrashReportingStaysOutOfBuiltInProfiles() throws {
        let catalog = try Catalog.loadBundled()
        for label in Catalog.crashReporting {
            XCTAssertEqual(catalog.service(label: label)?.autoProfilesAllowed, false, label)
            XCTAssertNotNil(catalog.service(label: label)?.summary, label)
        }
        for profile in BuiltInProfiles.all(catalog) {
            XCTAssertTrue(Set(profile.disabledServices).isDisjoint(with: Catalog.crashReporting), profile.id)
        }
    }

    func testOlderProfilesStillOpenWithoutServicesTheCatalogNowPreserves() throws {
        let catalog = try Catalog.loadBundled()
        let validator = ProfileValidator(catalog: catalog)
        var old = OptimizationProfile(id: "perfil-antigo", name: LocalizedText(ptBR: "Antigo", en: "Old"),
                                      summary: LocalizedText(ptBR: "", en: ""))
        old.disabledServices = ["com.apple.ReportCrash", "com.apple.metrickitd"]
        XCTAssertEqual(try validator.importProfile(validator.export(old)).disabledServices, ["com.apple.metrickitd"])
        XCTAssertThrowsError(try validator.validate(old))
    }

    func testCatalogExplainsOperationsInPlainLanguage() throws {
        let catalog = try Catalog.loadBundled()
        let service = SystemOperation.enableService(label: "com.apple.ReportCrash", domain: .user)
        XCTAssertEqual(catalog.summary(of: service)?.en, "Creates reports when an app crashes")
        XCTAssertNil(catalog.summary(of: .quarantine(path: "~/Library/Caches/x")))
    }

    func testReappliesOnlyWhatMacOSTurnedBackOnAndForgetsRestoredItems() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let journal = try TransactionJournal(directory: dir)
        let backend = InMemoryBackend(disabledServices: ["user/a": false, "user/b": true, "system/c": false],
                                      existingServices: ["user/a", "user/b", "system/c"])
        let validator = OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester"))
        let planner = OperationPlanner(validator: validator, context: SystemContext(macOS: MacOSVersion(26, 1), sipEnabled: true))
        let catalog = try Catalog.loadBundled()
        let executor = OperationExecutor(backend: backend, journal: journal, validator: validator)
        let plan = planner.plan(title: "perfil", requests: [
            (.disableService(label: "a", domain: .user), .low, nil),
            (.disableService(label: "b", domain: .user), .low, nil),
            (.disableService(label: "c", domain: .system), .low, nil),
        ], backend: backend)
        let report = try executor.apply(plan, policy: .continueOnFailure)

        // "a" foi desativado, "b" já estava; "c" é do sistema e fica de fora.
        XCTAssertEqual(ProfileGuard.desiredDisabled(from: journal.all().transactions).map(\.label).sorted(), ["a", "b"])

        // Nada a fazer enquanto tudo continua desativado.
        XCTAssertTrue(ProfileGuard.plan(transactions: journal.all().transactions, catalog: catalog, planner: planner, backend: backend).executable.isEmpty)

        // O macOS religou "a": só ele é reaplicado.
        backend.disabledServices["user/a"] = false
        let again = ProfileGuard.plan(transactions: journal.all().transactions, catalog: catalog, planner: planner, backend: backend)
        XCTAssertEqual(again.executable.map(\.operation), [.disableService(label: "a", domain: .user)])
        _ = try executor.apply(again)
        XCTAssertEqual(backend.disabledServices["user/a"], true)

        // Restaurar a transação original religa "a" e ele sai da lista.
        _ = try executor.restore(transactionID: report.transaction.id)
        let restore2 = journal.all().transactions.first { $0.title == ProfileGuard.transactionTitle }!
        _ = try? executor.restore(transactionID: restore2.id)
        XCTAssertEqual(ProfileGuard.desiredDisabled(from: journal.all().transactions).map(\.label), ["b"])
    }

    /// Uma atualização do macOS desfaz um ajuste: o app reaplica só esse, e esquece o que foi restaurado.
    func testReappliesPreferencesUndoneByMacOSOnlyWhenAsked() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let journal = try TransactionJournal(directory: dir)
        let recents = PreferenceTarget(domain: "com.apple.dock", key: "show-recents")
        let backend = InMemoryBackend(preferences: ["user|com.apple.dock|show-recents": .bool(true)])
        let validator = OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester"))
        let planner = OperationPlanner(validator: validator, context: SystemContext(macOS: MacOSVersion(26, 1), sipEnabled: true))
        let catalog = try Catalog.loadBundled()
        let executor = OperationExecutor(backend: backend, journal: journal, validator: validator)
        let report = try executor.apply(planner.plan(title: "ajuste", requests: [
            (operation: .setPreference(recents, .bool(false)), risk: .low, service: nil),
        ], backend: backend))

        XCTAssertEqual(ProfileGuard.desiredPreferences(from: journal.all().transactions).map { $0.target }, [recents])
        func plan(_ include: Bool) -> OperationPlan {
            ProfileGuard.plan(transactions: journal.all().transactions, catalog: catalog, planner: planner,
                              backend: backend, includePreferences: include)
        }
        XCTAssertTrue(plan(true).executable.isEmpty)

        // O macOS voltou o ajuste ao padrão: só o app (não o agente de login) reaplica.
        backend.preferences["user|com.apple.dock|show-recents"] = .bool(true)
        XCTAssertTrue(plan(false).executable.isEmpty)
        XCTAssertEqual(plan(true).executable.map(\.operation), [.setPreference(recents, .bool(false))])
        _ = try executor.apply(plan(true))
        XCTAssertEqual(try backend.readPreference(recents), .bool(false))

        // Restaurado pelo usuário: o DebloatCore deixa de cuidar dessa chave.
        _ = try executor.restore(transactionID: report.transaction.id)
        XCTAssertTrue(ProfileGuard.desiredPreferences(from: journal.all().transactions).isEmpty)
    }
}

final class ExtensionElectionTests: XCTestCase {
    func testDisablingAnExtensionIsJournaledAndRestoredToItsDefault() throws {
        let backend = InMemoryBackend()
        backend.extensions = ["x.y.ext": .default]
        let journal = try TransactionJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let validator = OperationValidator(pathPolicy: PathPolicy(home: "/Users/tester"))
        let planner = OperationPlanner(validator: validator, context: SystemContext(macOS: MacOSVersion(26, 1), sipEnabled: true))
        let plan = planner.plan(title: "ext", requests: [
            (.setExtension(id: "x.y.ext", election: .ignore), .low, nil),
            (.setExtension(id: "missing.ext", election: .ignore), .low, nil),
        ], backend: backend)
        XCTAssertEqual(plan.executable.count, 1)
        XCTAssertEqual(plan.blocked.count, 1)
        let executor = OperationExecutor(backend: backend, journal: journal, validator: validator)
        let report = try executor.apply(plan)
        XCTAssertEqual(backend.extensions["x.y.ext"], .ignore)
        _ = try executor.restore(transactionID: report.transaction.id)
        XCTAssertEqual(backend.extensions["x.y.ext"], .default)
    }
}

final class JournalOrderTests: XCTestCase {
    /// Aplicar e restaurar no mesmo segundo não pode inverter a ordem do histórico.
    func testKeepsOrderWithinTheSameSecondAndReadsOldFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let journal = try TransactionJournal(directory: dir)
        let second = Date(timeIntervalSince1970: 1_800_000_000)
        var apply = ChangeTransaction(kind: .apply, title: "a", createdAt: second.addingTimeInterval(0.2))
        apply.state = .committed
        var restore = ChangeTransaction(kind: .restore, title: "r", createdAt: second.addingTimeInterval(0.7),
                                        restoresTransactionID: apply.id)
        restore.state = .committed
        try journal.save(restore)
        try journal.save(apply)
        XCTAssertEqual(journal.all().transactions.map(\.title), ["r", "a"])

        // Arquivo antigo, só com segundos: continua legível e, no empate, a restauração vem depois.
        let oldID = UUID()
        let old = """
        {"createdAt":"2027-01-15T08:00:00Z","entries":[],"id":"\(oldID.uuidString)","kind":"apply","macOSVersion":"27.3","state":"committed","title":"velho"}
        """
        try Data(old.utf8).write(to: dir.appendingPathComponent("\(oldID.uuidString).json"))
        let all = journal.all()
        XCTAssertTrue(all.unreadable.isEmpty)
        XCTAssertEqual(all.transactions.map(\.title), ["r", "a", "velho"])
        var tiedRestore = restore
        tiedRestore.createdAt = apply.createdAt
        XCTAssertTrue(apply.happened(before: tiedRestore))
        XCTAssertFalse(tiedRestore.happened(before: apply))
    }
}
