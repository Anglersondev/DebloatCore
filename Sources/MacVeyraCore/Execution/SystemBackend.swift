import Foundation

public enum BackendError: Error, Equatable, CustomStringConvertible {
    case privilegeRequired
    case helperUnavailable
    case commandFailed(String)
    case timedOut(String)
    case notFound(String)
    case unsupported(String)

    public var description: String {
        switch self {
        case .privilegeRequired: return "A operação exige autorização de administrador."
        case .helperUnavailable: return "O componente administrativo do DebloatCore não está instalado."
        case .commandFailed(let m): return "Falha ao executar: \(m)"
        case .timedOut(let m): return "Tempo esgotado: \(m)"
        case .notFound(let m): return "Não encontrado: \(m)"
        case .unsupported(let m): return "Não suportado: \(m)"
        }
    }
}

public struct OperationResult: Sendable, Equatable {
    public var quarantineEntryID: String?
    public init(quarantineEntryID: String? = nil) { self.quarantineEntryID = quarantineEntryID }
}

/// Fronteira entre o núcleo e o sistema. O backend real (MacVeyraSystem) usa
/// launchctl/CFPreferences/FileManager com argumentos separados; o backend em
/// memória serve para simulação e testes.
public protocol SystemBackend: AnyObject, Sendable {
    /// `true` desativado, `false` ativo, `nil` desconhecido.
    func isServiceDisabled(label: String, domain: LaunchdDomainKind) throws -> Bool?
    /// Se o serviço existe nesta instalação do macOS.
    func serviceExists(label: String, domain: LaunchdDomainKind) -> Bool
    /// Domínios onde o serviço está definido (LaunchDaemons → system, LaunchAgents → user).
    func serviceDomains(label: String) -> [LaunchdDomainKind]
    /// Se a Apple entrega o serviço desligado (chave `Disabled` do plist); `nil` quando não dá para saber.
    func serviceDisabledByDefault(label: String, domain: LaunchdDomainKind) -> Bool?
    func readPreference(_ target: PreferenceTarget) throws -> PreferenceValue
    func fileExists(atPath path: String) -> Bool
    /// Se há meio de executar operações privilegiadas agora (helper instalado e autorizado).
    var canPerformPrivilegedOperations: Bool { get }
    func perform(_ operation: SystemOperation, quarantineEntryID: String?) throws -> OperationResult
    func hasQuarantinedItem(id: String, originalPath: String) -> Bool
    func refreshObservedState()
    /// Escolha atual de uma extensão do PluginKit; `nil` quando ela não existe.
    func extensionElection(id: String) throws -> ExtensionElection?
}

public extension SystemBackend {
    func refreshObservedState() {}
    func extensionElection(id: String) throws -> ExtensionElection? { nil }
    func serviceDisabledByDefault(label: String, domain: LaunchdDomainKind) -> Bool? { nil }

    func perform(_ operation: SystemOperation) throws -> OperationResult {
        try perform(operation, quarantineEntryID: nil)
    }
}

/// Backend totalmente em memória: usado no modo Simulação e nos testes.
public final class InMemoryBackend: SystemBackend, @unchecked Sendable {
    private let lock = NSLock()
    public var disabledServices: [String: Bool]
    public var existingServices: Set<String>
    public var preferences: [String: PreferenceValue]
    public var files: Set<String>
    public var extensions: [String: ExtensionElection] = [:]
    public var quarantine: [String: String] = [:]
    public var privileged: Bool
    /// Serviços que a Apple entrega desligados.
    public var shippedDisabled: Set<String> = []
    /// Rótulos cuja operação deve falhar (testes de falha e rollback).
    public var failingSubjects: Set<String> = []
    /// Rótulos que "voltam" sozinhos depois de desativados (simula SIP/launchd).
    public var selfReenablingServices: Set<String> = []
    public private(set) var performed: [SystemOperation] = []

    public init(disabledServices: [String: Bool] = [:], existingServices: Set<String> = [],
                preferences: [String: PreferenceValue] = [:], files: Set<String> = [], privileged: Bool = true) {
        self.disabledServices = disabledServices
        self.existingServices = existingServices
        self.preferences = preferences
        self.files = files
        self.privileged = privileged
    }

    static func key(_ label: String, _ d: LaunchdDomainKind) -> String { "\(d.rawValue)/\(label)" }
    static func key(_ t: PreferenceTarget) -> String { "\(t.scope.rawValue)|\(t.domain)|\(t.key)" }

    public func isServiceDisabled(label: String, domain: LaunchdDomainKind) throws -> Bool? {
        lock.lock(); defer { lock.unlock() }
        return disabledServices[Self.key(label, domain)] ?? false
    }

    public func serviceExists(label: String, domain: LaunchdDomainKind) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return existingServices.contains(Self.key(label, domain))
    }

    public func serviceDomains(label: String) -> [LaunchdDomainKind] {
        lock.lock(); defer { lock.unlock() }
        return LaunchdDomainKind.allCases.filter { existingServices.contains(Self.key(label, $0)) }
    }

    public func serviceDisabledByDefault(label: String, domain: LaunchdDomainKind) -> Bool? {
        lock.lock(); defer { lock.unlock() }
        let key = Self.key(label, domain)
        return existingServices.contains(key) ? shippedDisabled.contains(key) : nil
    }

    public func readPreference(_ target: PreferenceTarget) throws -> PreferenceValue {
        lock.lock(); defer { lock.unlock() }
        return preferences[Self.key(target)] ?? .absent
    }

    public func fileExists(atPath path: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return files.contains(path)
    }

    public var canPerformPrivilegedOperations: Bool { privileged }

    public func hasQuarantinedItem(id: String, originalPath: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return quarantine[id] == originalPath
    }

    public func extensionElection(id: String) throws -> ExtensionElection? {
        lock.lock(); defer { lock.unlock() }
        return extensions[id]
    }

    public func perform(_ operation: SystemOperation, quarantineEntryID: String?) throws -> OperationResult {
        lock.lock(); defer { lock.unlock() }
        if operation.requiresPrivilege && !privileged { throw BackendError.privilegeRequired }
        if failingSubjects.contains(operation.subjectKey) { throw BackendError.commandFailed(operation.subjectKey) }
        performed.append(operation)
        switch operation {
        case .disableService(let l, let d):
            disabledServices[Self.key(l, d)] = !selfReenablingServices.contains(l)
        case .enableService(let l, let d):
            disabledServices[Self.key(l, d)] = false
        case .setPreference(let t, let v):
            if v == .absent { preferences.removeValue(forKey: Self.key(t)) } else { preferences[Self.key(t)] = v }
        case .quarantine(let path), .quarantineApplication(let path, _):
            guard files.remove(path) != nil else { throw BackendError.notFound(path) }
            let id = quarantineEntryID ?? UUID().uuidString
            quarantine[id] = path
            return OperationResult(quarantineEntryID: id)
        case .restoreFromQuarantine(let id, let path):
            guard quarantine[id] == path else { throw BackendError.notFound(id) }
            guard !files.contains(path) else { throw BackendError.commandFailed("já existe um item em \(path)") }
            quarantine.removeValue(forKey: id)
            files.insert(path)
        case .setExtension(let id, let e):
            guard extensions[id] != nil else { throw BackendError.notFound(id) }
            extensions[id] = e
        }
        return OperationResult()
    }
}
