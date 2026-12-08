import Foundation

public enum StepDisposition: Hashable, Sendable {
    /// Será executada.
    case change
    /// Já está no estado desejado: não reaplicar (idempotência).
    case alreadyApplied
    /// Não será executada, com motivo explicado ao usuário.
    case blocked(BlockReason)
}

public enum BlockReason: Hashable, Sendable, CustomStringConvertible {
    case invalid(String)
    case protectedService
    case serviceMissing
    case stateUnavailable
    case requiresSIPDisabled
    case requiresPrivilege
    case unvalidatedRelease(MacOSVersion)
    case incompatible(String)
    case conflict(String)

    public var description: String {
        switch self {
        case .invalid(let m): return LocalizedText(ptBR: "Parâmetros inválidos: \(m)", en: "Invalid parameters: \(m)").localized
        case .protectedService: return LocalizedText(ptBR: "Serviço essencial protegido pelo DebloatCore.", en: "DebloatCore protects this essential service.").localized
        case .serviceMissing: return LocalizedText(ptBR: "Serviço não existe nesta versão do macOS.", en: "This service is unavailable on this macOS version.").localized
        case .stateUnavailable:
            return LocalizedText(ptBR: "O estado anterior do serviço não pôde ser confirmado. Sem ele, a restauração não pode ser garantida.",
                                 en: "The previous service state could not be confirmed, so it cannot be safely restored.").localized
        case .requiresSIPDisabled:
            return LocalizedText(ptBR: "Este serviço fica bloqueado quando o SIP está ativo ou seu estado não pode ser confirmado.",
                                 en: "This service is blocked when SIP is enabled or its status cannot be confirmed.").localized
        case .requiresPrivilege: return LocalizedText(ptBR: "Exige o componente administrativo, que ainda não está instalado.", en: "This change requires the administrative helper.").localized
        case .unvalidatedRelease(let version):
            return LocalizedText(ptBR: "Este ajuste de risco alto ainda precisa ser validado no macOS \(version).",
                                 en: "This high-risk change still needs validation on macOS \(version).").localized
        case .incompatible(let m): return LocalizedText(ptBR: "Incompatível: \(m)", en: "Incompatible: \(m)").localized
        case .conflict(let m): return LocalizedText(ptBR: "Conflito: \(m)", en: "Conflict: \(m)").localized
        }
    }
}

public struct PlannedStep: Hashable, Sendable, Identifiable {
    public var id: String { "\(operation.subjectKey)#\(operation.hashValue)#\(disposition)" }
    public var operation: SystemOperation
    public var prior: PriorState
    public var disposition: StepDisposition
    public var risk: RiskLevel
    public var explanation: String?
}

public struct OperationPlan: Sendable {
    public var title: String
    public var profileID: String?
    public var steps: [PlannedStep]

    public var executable: [PlannedStep] { steps.filter { $0.disposition == .change } }
    public var skipped: [PlannedStep] { steps.filter { $0.disposition == .alreadyApplied } }
    public var blocked: [PlannedStep] {
        steps.filter { if case .blocked = $0.disposition { return true } else { return false } }
    }
    public var requiresPrivilege: Bool { executable.contains { $0.operation.requiresPrivilege } }
    public var highestRisk: RiskLevel? { executable.map(\.risk).max() }
}

/// Contexto do sistema que influencia o plano.
public struct SystemContext: Sendable {
    public var macOS: MacOSVersion
    public var sipEnabled: Bool?
    /// Builds ainda não validadas desabilitam operações arriscadas (seção 28).
    public var validatedMajorVersions: Set<Int>

    public init(macOS: MacOSVersion = .current, sipEnabled: Bool?, validatedMajorVersions: Set<Int> = []) {
        self.macOS = macOS
        self.sipEnabled = sipEnabled
        self.validatedMajorVersions = validatedMajorVersions
    }

    public var isValidatedRelease: Bool { validatedMajorVersions.contains(macOS.major) }
}

/// Monta o plano: Analisar → Identificar → Simular (seção 24). Nada é executado aqui.
public struct OperationPlanner: Sendable {
    public var validator: OperationValidator
    public var context: SystemContext

    public init(validator: OperationValidator, context: SystemContext) {
        self.validator = validator
        self.context = context
    }

    public func plan(title: String, profileID: String? = nil,
                     requests: [(operation: SystemOperation, risk: RiskLevel, service: ServiceEntry?)],
                     blockedOperations: [SystemOperation: BlockReason] = [:],
                     backend: SystemBackend) -> OperationPlan {
        var steps: [PlannedStep] = []
        let operations = requests.map { (try? validator.validatedOperation($0.operation)) ?? $0.operation }
        let bySubject = Dictionary(grouping: operations, by: \.subjectKey)
        var seen = Set<SystemOperation>()
        for (req, op) in zip(requests, operations) where seen.insert(op).inserted {
            let conflicts = Set(bySubject[op.subjectKey] ?? []).count > 1
            let block = conflicts ? BlockReason.conflict(LocalizedText(ptBR: "o plano pede mudanças incompatíveis para este item", en: "the plan requests conflicting changes for this item").localized) : blockedOperations[req.operation]
            if let block {
                steps.append(PlannedStep(operation: op, prior: .none, disposition: .blocked(block),
                                         risk: req.risk, explanation: block.description))
            } else {
                steps.append(planStep(op, risk: req.risk, service: req.service, backend: backend))
            }
        }
        return OperationPlan(title: title, profileID: profileID, steps: steps)
    }

    func planStep(_ op: SystemOperation, risk: RiskLevel, service: ServiceEntry?, backend: SystemBackend) -> PlannedStep {
        func blocked(_ r: BlockReason, prior: PriorState = .none) -> PlannedStep {
            PlannedStep(operation: op, prior: prior, disposition: .blocked(r), risk: risk, explanation: r.description)
        }
        do {
            try validator.validate(op)
        } catch ValidationError.protectedService {
            return blocked(.protectedService)
        } catch {
            return blocked(.invalid(String(describing: error)))
        }
        if let s = service, let min = s.minimumMacOS, context.macOS.major < min {
            return blocked(.incompatible(LocalizedText(ptBR: "requer macOS \(min) ou posterior", en: "requires macOS \(min) or later").localized))
        }
        if case .disableService = op, risk == .critical { return blocked(.protectedService) }
        if !context.isValidatedRelease && risk >= .high {
            return blocked(.unvalidatedRelease(context.macOS))
        }
        switch op {
        case .disableService(let label, let domain), .enableService(let label, let domain):
            guard backend.serviceExists(label: label, domain: domain) else { return blocked(.serviceMissing) }
            let disabled: Bool? = try? backend.isServiceDisabled(label: label, domain: domain)
            let prior = PriorState.service(disabled: disabled)
            let wantDisabled: Bool
            if case .disableService = op { wantDisabled = true } else { wantDisabled = false }
            if wantDisabled, service?.requiresSIPDisabled == true, context.sipEnabled != false {
                return blocked(.requiresSIPDisabled, prior: prior)
            }
            guard let disabled else { return blocked(.stateUnavailable, prior: prior) }
            if disabled == wantDisabled {
                return PlannedStep(operation: op, prior: prior, disposition: .alreadyApplied, risk: risk, explanation: nil)
            }
            if op.requiresPrivilege && !backend.canPerformPrivilegedOperations {
                return blocked(.requiresPrivilege, prior: prior)
            }
            return PlannedStep(operation: op, prior: prior, disposition: .change, risk: risk, explanation: nil)
        case .setPreference(let target, let value):
            let current: PreferenceValue
            do { current = try backend.readPreference(target) } catch {
                return blocked(.invalid(LocalizedText(ptBR: "não foi possível ler \(target): \(error)", en: "could not read \(target): \(error)").localized))
            }
            let prior = PriorState.preference(current)
            if current == value {
                return PlannedStep(operation: op, prior: prior, disposition: .alreadyApplied, risk: risk, explanation: nil)
            }
            if op.requiresPrivilege && !backend.canPerformPrivilegedOperations {
                return blocked(.requiresPrivilege, prior: prior)
            }
            return PlannedStep(operation: op, prior: prior, disposition: .change, risk: risk, explanation: nil)
        case .quarantine(let path), .quarantineApplication(let path, _):
            let exists = backend.fileExists(atPath: path)
            if !exists {
                return PlannedStep(operation: op, prior: .file(existed: false), disposition: .alreadyApplied, risk: risk, explanation: nil)
            }
            return PlannedStep(operation: op, prior: .file(existed: true), disposition: .change, risk: risk, explanation: nil)
        case .setExtension(let id, let election):
            guard let current = (try? backend.extensionElection(id: id)) ?? nil else { return blocked(.serviceMissing) }
            let prior = PriorState.extensionElection(current)
            if current == election {
                return PlannedStep(operation: op, prior: prior, disposition: .alreadyApplied, risk: risk, explanation: nil)
            }
            return PlannedStep(operation: op, prior: prior, disposition: .change, risk: risk, explanation: nil)
        case .restoreFromQuarantine(_, let path):
            if backend.fileExists(atPath: path) {
                return blocked(.conflict(LocalizedText(ptBR: "já existe um item em \(path)", en: "an item already exists at \(path)").localized), prior: .file(existed: true))
            }
            return PlannedStep(operation: op, prior: .file(existed: false), disposition: .change, risk: risk, explanation: nil)
        }
    }
}
