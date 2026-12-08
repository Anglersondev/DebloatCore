import XCTest
@testable import MacVeyraCore

final class ProfileGuardTests: XCTestCase {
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
