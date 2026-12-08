import Foundation

public enum FailurePolicy: Sendable {
    /// Para na primeira falha e desfaz o que já foi aplicado nesta transação.
    case stopAndRollback
    /// Continua; as falhas ficam registradas.
    case continueOnFailure
}

public struct ExecutionReport: Sendable {
    public var transaction: ChangeTransaction
    public var verified: Int { transaction.entries.filter { $0.status == .verified }.count }
    public var failed: [JournalEntry] { transaction.entries.filter { $0.status == .failed } }
    public var rolledBack: Bool { transaction.state == .rolledBack }
}

/// Aplica planos com diário, verificação posterior e restauração.
public final class OperationExecutor: Sendable {
    public let backend: SystemBackend
    public let journal: TransactionJournal
    public let validator: OperationValidator

    public init(backend: SystemBackend, journal: TransactionJournal, validator: OperationValidator) {
        self.backend = backend
        self.journal = journal
        self.validator = validator
    }

    /// O chamador mostra a prévia e obtém autorização para os passos do plano.
    @discardableResult
    public func apply(_ plan: OperationPlan, policy: FailurePolicy = .stopAndRollback,
                      isCancelled: () -> Bool = { false }) throws -> ExecutionReport {
        try journal.withExclusiveOperation {
            try requireRecoveredJournal()
            var tx = ChangeTransaction(kind: .apply, title: plan.title, profileID: plan.profileID)
            for step in plan.skipped {
                tx.entries.append(JournalEntry(operation: step.operation, prior: step.prior, status: .skipped,
                                               message: "já estava aplicado"))
            }
            try journal.save(tx)

            for step in plan.executable {
                if isCancelled() { return try rollback(&tx) }
                let ok = try run(step.operation, expected: step.prior, in: &tx)
                if !ok && policy == .stopAndRollback { return try rollback(&tx) }
            }
            if isCancelled() { return try rollback(&tx) }
            return try finish(&tx, as: tx.entries.contains { $0.status == .failed } ? .failed : .committed)
        }
    }

    private func run(_ request: SystemOperation, expected: PriorState? = nil,
                     in tx: inout ChangeTransaction) throws -> Bool {
        var entry = JournalEntry(operation: request, prior: .none)
        entry.attempted = false
        do {
            backend.refreshObservedState()
            let op = try validator.validatedOperation(request)
            let prior = try currentPrior(for: op)
            entry.operation = op
            entry.prior = prior
            if let expected, expected != prior {
                if try alreadyDesired(op) {
                    entry.status = .skipped
                    entry.message = "já estava aplicado na verificação anterior à execução"
                } else {
                    throw BackendError.commandFailed("o estado mudou desde a prévia. Gere um novo plano.")
                }
            }
        } catch {
            entry.status = .failed
            entry.message = String(describing: error)
        }
        if entry.status != .pending {
            tx.entries.append(entry)
            try journal.save(tx)
            return entry.status == .skipped
        }

        if entry.operation.quarantineSourcePath != nil { entry.quarantineEntryID = entry.id.uuidString }
        entry.attempted = true
        let index = tx.entries.count
        tx.entries.append(entry)
        try journal.save(tx)
        do {
            _ = try backend.perform(entry.operation, quarantineEntryID: entry.quarantineEntryID)
            guard try verify(entry.operation, quarantineID: entry.quarantineEntryID) else {
                throw BackendError.commandFailed("a verificação posterior não confirmou a mudança")
            }
            entry.status = .verified
        } catch {
            entry.status = .failed
            entry.message = String(describing: error)
        }
        tx.entries[index] = entry
        try journal.save(tx)
        return entry.status == .verified
    }

    /// Só preferências e serviços podem ter sido aplicados de forma equivalente por outra ferramenta.
    private func alreadyDesired(_ op: SystemOperation) throws -> Bool {
        switch op {
        case .quarantine, .quarantineApplication, .restoreFromQuarantine: return false
        default: return try verify(op)
        }
    }

    private func verify(_ op: SystemOperation, quarantineID: String? = nil) throws -> Bool {
        switch op {
        case .disableService(let l, let d):
            return try backend.isServiceDisabled(label: l, domain: d) == true
        case .enableService(let l, let d):
            return try backend.isServiceDisabled(label: l, domain: d) == false
        case .setPreference(let t, let v):
            return try backend.readPreference(t) == v
        case .quarantine(let path), .quarantineApplication(let path, _):
            guard let quarantineID else { return false }
            return !backend.fileExists(atPath: path) && backend.hasQuarantinedItem(id: quarantineID, originalPath: path)
        case .restoreFromQuarantine(let id, let path):
            return backend.fileExists(atPath: path) && !backend.hasQuarantinedItem(id: id, originalPath: path)
        case .setExtension(let id, let e):
            return try backend.extensionElection(id: id) == e
        }
    }

    private func restoreOperation(for entry: JournalEntry) throws -> SystemOperation? {
        backend.refreshObservedState()
        let operation = try validator.validatedOperation(entry.operation)
        if try currentPrior(for: operation) == entry.prior {
            // Se o item ainda está na quarentena, um caminho ocupado não comprova restauração.
            if let path = operation.quarantineSourcePath, let id = entry.quarantineEntryID,
               backend.hasQuarantinedItem(id: id, originalPath: path) {
                throw BackendError.commandFailed("o destino da restauração está ocupado")
            }
            return nil
        }
        guard let inverse = entry.inverse, try verify(operation, quarantineID: entry.quarantineEntryID) else {
            throw BackendError.commandFailed("o estado atual diverge da alteração registrada")
        }
        return try validator.validatedOperation(inverse)
    }

    private func rollback(_ tx: inout ChangeTransaction) throws -> ExecutionReport {
        var incomplete = false
        for index in tx.entries.indices.reversed() {
            let entry = tx.entries[index]
            guard entry.attempted != false, [.pending, .applied, .verified, .failed].contains(entry.status) else { continue }
            do {
                if let inverse = try restoreOperation(for: entry) {
                    _ = try backend.perform(inverse)
                    guard try verify(inverse) else { throw BackendError.commandFailed("restauração não confirmada") }
                }
                if entry.status == .failed { tx.entries[index].attempted = false }
                else { tx.entries[index].status = .restored }
            } catch {
                incomplete = true
                tx.entries[index].message = [entry.message, "restauração falhou: \(error)"].compactMap { $0 }.joined(separator: " | ")
            }
            try journal.save(tx)
        }
        return try finish(&tx, as: incomplete ? .recoveryNeeded : .rolledBack)
    }

    private func finish(_ tx: inout ChangeTransaction, as state: TransactionState) throws -> ExecutionReport {
        tx.state = state
        tx.finishedAt = state == .recoveryNeeded ? nil : Date()
        try journal.save(tx)
        return ExecutionReport(transaction: tx)
    }

    /// Restaura uma transação inteira ou apenas as entradas indicadas.
    @discardableResult
    public func restore(transactionID: UUID, onlyEntries: Set<UUID>? = nil) throws -> ExecutionReport {
        try journal.withExclusiveOperation {
            try requireRecoveredJournal()
            var original = try journal.load(transactionID)
            guard original.kind == .apply, original.state != .open, original.state != .recoveryNeeded else {
                throw BackendError.commandFailed("recupere a transação interrompida antes de solicitar restauração")
            }
            var tx = ChangeTransaction(kind: .restore, title: "Restaurar: \(original.title)",
                                       profileID: original.profileID, restoresTransactionID: original.id)
            tx.restoringEntries = onlyEntries
            try journal.save(tx)
            return try completeRestore(&tx, original: &original)
        }
    }

    private func completeRestore(_ tx: inout ChangeTransaction, original: inout ChangeTransaction) throws -> ExecutionReport {
        var failed = false
        // Se uma restauração foi interrompida, verifica a última tentativa antes de retomá-la.
        for index in tx.entries.indices where [.pending, .applied].contains(tx.entries[index].status) {
            let entry = tx.entries[index]
            let recorded = try validator.validatedOperation(entry.operation)
            tx.entries[index].status = try verify(recorded) ? .verified : .skipped
        }
        for entry in original.restorableEntries where tx.restoringEntries?.contains(entry.id) ?? true {
            let inverse: SystemOperation?
            do {
                inverse = try restoreOperation(for: entry)
            } catch {
                failed = true
                if let operation = entry.inverse {
                    var errorEntry = JournalEntry(operation: operation, prior: .none, status: .failed,
                                                 message: String(describing: error))
                    errorEntry.attempted = false
                    tx.entries.append(errorEntry)
                }
                continue
            }
            if let inverse, try !run(inverse, in: &tx) {
                failed = true
                continue
            }
            if let i = original.entries.firstIndex(where: { $0.id == entry.id }) {
                original.entries[i].status = .restored
                try journal.save(original)
            }
        }
        return try finish(&tx, as: failed ? .failed : .committed)
    }

    @discardableResult
    public func recoverInterrupted(_ id: UUID) throws -> ExecutionReport {
        try journal.withExclusiveOperation {
            var tx = try journal.load(id)
            guard tx.state == .open || tx.state == .recoveryNeeded else { return ExecutionReport(transaction: tx) }
            if let originalID = tx.restoresTransactionID, tx.kind == .restore {
                var original = try journal.load(originalID)
                return try completeRestore(&tx, original: &original)
            }
            return try rollback(&tx)
        }
    }

    private func requireRecoveredJournal() throws {
        guard journal.incompleteTransactions().isEmpty else {
            throw BackendError.commandFailed("há transações interrompidas no Histórico. Conclua a recuperação primeiro")
        }
    }

    private func currentPrior(for op: SystemOperation) throws -> PriorState {
        switch op {
        case .disableService(let l, let d), .enableService(let l, let d):
            guard let disabled = try backend.isServiceDisabled(label: l, domain: d) else {
                throw BackendError.commandFailed("o estado do serviço não está disponível")
            }
            return .service(disabled: disabled)
        case .setPreference(let t, _):
            return .preference(try backend.readPreference(t))
        case .quarantine(let p), .quarantineApplication(let p, _), .restoreFromQuarantine(_, let p):
            return .file(existed: backend.fileExists(atPath: p))
        case .setExtension(let id, _):
            guard let current = try backend.extensionElection(id: id) else {
                throw BackendError.notFound(id)
            }
            return .extensionElection(current)
        }
    }
}
