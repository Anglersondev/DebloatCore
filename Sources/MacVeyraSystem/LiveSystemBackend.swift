import Foundation
import MacVeyraCore

/// Backend real. Operações do domínio do usuário são executadas diretamente;
/// operações privilegiadas exigem o helper (ainda não instalado nesta versão),
/// e por isso são recusadas com `helperUnavailable` em vez de pedir senha.
public final class LiveSystemBackend: SystemBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var definedCache: [LaunchdDomainKind: Set<String>]?
    private var disabledCache: [LaunchdDomainKind: [String: Bool]] = [:]
    public let quarantine: QuarantineStore

    public init(quarantine: QuarantineStore = QuarantineStore()) {
        self.quarantine = quarantine
    }

    public func invalidateCaches() {
        lock.lock(); defer { lock.unlock() }
        definedCache = nil
        disabledCache = [:]
    }

    private func defined() -> [LaunchdDomainKind: Set<String>] {
        lock.lock(); defer { lock.unlock() }
        if let c = definedCache { return c }
        let c = LaunchdProbe.definedLabels()
        definedCache = c
        return c
    }

    public func isServiceDisabled(label: String, domain: LaunchdDomainKind) throws -> Bool? {
        lock.lock()
        let cached = disabledCache[domain]
        lock.unlock()
        let map: [String: Bool]
        if let cached { map = cached } else {
            guard let m = LaunchdProbe.disabledMap(domain: domain) else { return nil }
            lock.lock(); disabledCache[domain] = m; lock.unlock()
            map = m
        }
        // Ausente da lista = nunca foi desativado (estado padrão: ativo).
        return map[label] ?? false
    }

    public func serviceExists(label: String, domain: LaunchdDomainKind) -> Bool {
        defined()[domain]?.contains(label) ?? false
    }

    public func serviceDomains(label: String) -> [LaunchdDomainKind] {
        let d = defined()
        return LaunchdDomainKind.allCases.filter { d[$0]?.contains(label) ?? false }
    }

    public func readPreference(_ t: PreferenceTarget) throws -> PreferenceValue {
        let domain = (t.domain == "NSGlobalDomain" ? ".GlobalPreferences" : t.domain) as CFString
        let value: CFPropertyList?
        switch t.scope {
        case .user:
            value = CFPreferencesCopyValue(t.key as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        case .currentHost:
            value = CFPreferencesCopyValue(t.key as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        case .system:
            value = CFPreferencesCopyValue(t.key as CFString, domain, kCFPreferencesAnyUser, kCFPreferencesCurrentHost)
        }
        guard let v = PreferenceValue(plistObject: value) else {
            throw BackendError.unsupported("tipo de valor não suportado em \(t)")
        }
        return v
    }

    public func fileExists(atPath path: String) -> Bool {
        var isDir: ObjCBool = false
        // lstat: um link quebrado também "existe".
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir)
            || (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil
    }

    public var canPerformPrivilegedOperations: Bool { false }

    public func perform(_ op: SystemOperation) throws -> OperationResult {
        if op.requiresPrivilege { throw BackendError.helperUnavailable }
        defer { invalidateCaches() }
        switch op {
        case .disableService(let label, let domain):
            let target = "\(domain.launchctlDomain(uid: getuid()))/\(label)"
            try launchctl(["disable", target])
            // bootout falha se o serviço já não estiver carregado; isso não é erro.
            _ = try? ProcessRunner.run("/bin/launchctl", ["bootout", target])
        case .enableService(let label, let domain):
            try launchctl(["enable", "\(domain.launchctlDomain(uid: getuid()))/\(label)"])
        case .setPreference(let t, let v):
            let domain = (t.domain == "NSGlobalDomain" ? ".GlobalPreferences" : t.domain) as CFString
            let host = t.scope == .currentHost ? kCFPreferencesCurrentHost : kCFPreferencesAnyHost
            let cfValue: CFPropertyList? = v.plistObject.map { $0 as AnyObject }
            CFPreferencesSetValue(t.key as CFString, cfValue, domain, kCFPreferencesCurrentUser, host)
            guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, host) else {
                throw BackendError.commandFailed("não foi possível gravar \(t)")
            }
        case .quarantine(let path):
            let id = try quarantine.move(path)
            return OperationResult(quarantineEntryID: id)
        case .restoreFromQuarantine(let id, let path):
            try quarantine.restore(id: id, to: path)
        }
        return OperationResult()
    }

    private func launchctl(_ args: [String]) throws {
        let out = try ProcessRunner.run("/bin/launchctl", args)
        guard out.status == 0 else {
            throw BackendError.commandFailed("launchctl \(args.joined(separator: " ")): \(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
}

/// Quarentena recuperável: move itens para a pasta do MacVeyra em vez de apagar.
public final class QuarantineStore: @unchecked Sendable {
    public struct Entry: Codable, Sendable, Identifiable {
        public var id: String
        public var originalPath: String
        public var date: Date
        public var size: Int64?
    }

    public let root: URL
    private let fm = FileManager.default

    public init(root: URL = AppIdentity.supportDirectory().appendingPathComponent("Quarantine", isDirectory: true)) {
        self.root = root
    }

    public func move(_ path: String) throws -> String {
        let id = UUID().uuidString
        let dir = root.appendingPathComponent(id, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let src = URL(fileURLWithPath: path)
        let size = (try? fm.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value
        let entry = Entry(id: id, originalPath: path, date: Date(), size: size)
        try JSONEncoder().encode(entry).write(to: dir.appendingPathComponent("entry.json"), options: .atomic)
        try fm.moveItem(at: src, to: dir.appendingPathComponent("item", isDirectory: false))
        return id
    }

    public func restore(id: String, to path: String) throws {
        guard UUID(uuidString: id) != nil else { throw BackendError.notFound(id) }
        let dir = root.appendingPathComponent(id, isDirectory: true)
        let item = dir.appendingPathComponent("item")
        guard fm.fileExists(atPath: item.path) else { throw BackendError.notFound(id) }
        guard !fm.fileExists(atPath: path) else { throw BackendError.commandFailed("já existe um item em \(path)") }
        try fm.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: item, to: URL(fileURLWithPath: path))
        try? fm.removeItem(at: dir)
    }

    public func entries() -> [Entry] {
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return dirs.compactMap { d in
            (try? Data(contentsOf: d.appendingPathComponent("entry.json"))).flatMap { try? JSONDecoder().decode(Entry.self, from: $0) }
        }.sorted { $0.date > $1.date }
    }
}
