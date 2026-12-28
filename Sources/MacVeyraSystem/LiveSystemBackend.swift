import AppKit
import CoreFoundation
import Darwin
import Foundation
import MacVeyraCore

/// Backend real. Operações do domínio do usuário são executadas diretamente;
/// operações privilegiadas exigem o helper (ainda não instalado nesta versão),
/// e por isso são recusadas com `helperUnavailable` em vez de pedir senha.
public final class LiveSystemBackend: SystemBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var definedCache: [LaunchdDomainKind: [String: Set<Bool>]]?
    private enum DisabledSnapshot {
        case observed([String: Bool])
        case unavailable
    }
    private var disabledCache: [LaunchdDomainKind: DisabledSnapshot] = [:]
    public let quarantine: QuarantineStore

    public init(quarantine: QuarantineStore = QuarantineStore()) {
        self.quarantine = quarantine
    }

    public func invalidateCaches() {
        lock.lock(); defer { lock.unlock() }
        definedCache = nil
        disabledCache = [:]
    }

    /// Entre um passo e outro só o estado do launchd muda. Reler todos os plists a cada serviço
    /// deixava um plano grande muito lento; eles são relidos quando um plano novo é montado.
    public func refreshObservedState() {
        lock.lock(); defer { lock.unlock() }
        disabledCache = [:]
    }

    private func defined() -> [LaunchdDomainKind: [String: Set<Bool>]] {
        lock.lock(); defer { lock.unlock() }
        if let c = definedCache { return c }
        let c = LaunchdProbe.declaredDefaults()
        definedCache = c
        return c
    }

    public func isServiceDisabled(label: String, domain: LaunchdDomainKind) throws -> Bool? {
        lock.lock()
        let cached = disabledCache[domain]
        lock.unlock()
        let snapshot: DisabledSnapshot
        if let cached { snapshot = cached } else {
            snapshot = LaunchdProbe.disabledMap(domain: domain).map(DisabledSnapshot.observed) ?? .unavailable
            lock.lock(); disabledCache[domain] = snapshot; lock.unlock()
        }
        // Sem override, vale a chave `Disabled` do plist. A maioria dos serviços não tem
        // override, e tratá-los como desconhecidos bloqueava quase todo o catálogo.
        // A restauração grava um override explícito (`enable`), com o mesmo efeito.
        guard case .observed(let map) = snapshot else { return nil }
        return LaunchdServiceState.effectiveDisabled(override: map[label],
                                                     declaredDefaults: defined()[domain]?[label] ?? [])
    }

    public func serviceExists(label: String, domain: LaunchdDomainKind) -> Bool {
        defined()[domain]?[label] != nil
    }

    public func serviceDomains(label: String) -> [LaunchdDomainKind] {
        let d = defined()
        return LaunchdDomainKind.allCases.filter { d[$0]?[label] != nil }
    }

    public func serviceDisabledByDefault(label: String, domain: LaunchdDomainKind) -> Bool? {
        guard let declared = defined()[domain]?[label], declared.count == 1 else { return nil }
        return declared.first
    }

    public func readPreference(_ t: PreferenceTarget) throws -> PreferenceValue {
        let domain = Self.preferencesDomain(t.domain)
        let user: CFString
        let host: CFString
        switch t.scope {
        case .user:
            user = kCFPreferencesCurrentUser
            host = kCFPreferencesAnyHost
        case .currentHost:
            user = kCFPreferencesCurrentUser
            host = kCFPreferencesCurrentHost
        case .system:
            user = kCFPreferencesAnyUser
            host = kCFPreferencesCurrentHost
        }
        guard CFPreferencesSynchronize(domain, user, host) else {
            throw BackendError.commandFailed("não foi possível sincronizar \(t)")
        }
        let value = CFPreferencesCopyValue(t.key as CFString, domain, user, host)
        guard let v = PreferenceValue(plistObject: value) else {
            throw BackendError.unsupported("tipo de valor não suportado em \(t)")
        }
        return v
    }

    public func fileExists(atPath path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0
    }

    public var canPerformPrivilegedOperations: Bool { false }

    public func extensionElection(id: String) throws -> ExtensionElection? {
        try ExtensionProbe.election(id: id)
    }

    public func hasQuarantinedItem(id: String, originalPath: String) -> Bool {
        quarantine.contains(id: id, originalPath: originalPath)
    }

    public func perform(_ operation: SystemOperation, quarantineEntryID: String?) throws -> OperationResult {
        guard geteuid() != 0 else { throw BackendError.unsupported("execute o DebloatCore com sua conta de usuário") }
        let op = try OperationValidator(pathPolicy: quarantine.pathPolicy).validatedOperation(operation)
        if op.requiresPrivilege { throw BackendError.helperUnavailable }
        defer { refreshObservedState() }
        switch op {
        case .disableService(let label, let domain):
            let target = "\(domain.launchctlDomain(uid: getuid()))/\(label)"
            try launchctl(["disable", target])
        case .enableService(let label, let domain):
            try launchctl(["enable", "\(domain.launchctlDomain(uid: getuid()))/\(label)"])
        case .setPreference(let t, let v):
            let domain = Self.preferencesDomain(t.domain)
            let host = t.scope == .currentHost ? kCFPreferencesCurrentHost : kCFPreferencesAnyHost
            let cfValue: CFPropertyList? = v.plistObject.map { $0 as AnyObject }
            CFPreferencesSetValue(t.key as CFString, cfValue, domain, kCFPreferencesCurrentUser, host)
            guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, host) else {
                throw BackendError.commandFailed("não foi possível gravar \(t)")
            }
        case .quarantine(let path):
            let id = try quarantine.move(path, id: quarantineEntryID ?? UUID().uuidString)
            return OperationResult(quarantineEntryID: id)
        case .quarantineApplication(let path, let identity):
            let id = try quarantine.move(path, id: quarantineEntryID ?? UUID().uuidString, application: identity)
            return OperationResult(quarantineEntryID: id)
        case .restoreFromQuarantine(let id, let path):
            try quarantine.restore(id: id, to: path)
        case .setExtension(let id, let election):
            let out = try ProcessRunner.run("/usr/bin/pluginkit", ["-e", election.rawValue, "-i", id])
            guard out.status == 0 else {
                throw BackendError.commandFailed("pluginkit: \(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        }
        return OperationResult()
    }

    private static func preferencesDomain(_ name: String) -> CFString {
        name == "NSGlobalDomain" || name == ".GlobalPreferences" ? kCFPreferencesAnyApplication : name as CFString
    }

    private func launchctl(_ args: [String]) throws {
        let out = try ProcessRunner.run("/bin/launchctl", args)
        guard out.status == 0 else {
            throw BackendError.commandFailed("launchctl \(args.joined(separator: " ")): \(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
}

/// Quarentena recuperável: move itens para a pasta do DebloatCore em vez de apagar.
public final class QuarantineStore: @unchecked Sendable {
    public struct Entry: Codable, Sendable, Identifiable {
        public var id: String
        public var originalPath: String
        public var date: Date
        public var size: Int64?
    }

    public let root: URL
    let pathPolicy: PathPolicy
    private let fm = FileManager.default

    public init(root: URL = AppIdentity.supportDirectory().appendingPathComponent("Quarantine", isDirectory: true),
                pathPolicy: PathPolicy = PathPolicy(home: NSHomeDirectory())) {
        self.root = root
        self.pathPolicy = pathPolicy
    }

    public static func applicationIdentity(at url: URL) -> ApplicationIdentity? {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
              let bundle = Bundle(url: url), let identifier = bundle.bundleIdentifier else { return nil }
        return ApplicationIdentity(bundleIdentifier: identifier, device: info.st_dev, inode: info.st_ino,
                                   changeTimeSeconds: Int64(info.st_ctimespec.tv_sec),
                                   changeTimeNanoseconds: Int64(info.st_ctimespec.tv_nsec))
    }

    public func checkApplicationRemoval(at path: String, identity: ApplicationIdentity) throws {
        let operation = try OperationValidator(pathPolicy: pathPolicy)
            .validatedOperation(.quarantineApplication(path: path, identity: identity))
        guard case .quarantineApplication(let canonicalPath, _) = operation else { return }
        let url = URL(fileURLWithPath: canonicalPath, isDirectory: true)
        _ = try ownedItem(at: canonicalPath)
        guard Self.applicationIdentity(at: url) == identity else {
            throw BackendError.commandFailed(LocalizedText(ptBR: "O app mudou desde a prévia. Atualize o inventário.",
                                                           en: "The app changed since the preview. Refresh the inventory.").localized)
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: identity.bundleIdentifier)
        let binaryPrefix = canonicalPath + "/"
        guard running.allSatisfy(\.isTerminated),
              !ProcessProbe.allPIDs().contains(where: { ProcessProbe.executablePath(pid: $0)?.hasPrefix(binaryPrefix) == true }) else {
            throw BackendError.commandFailed(LocalizedText(ptBR: "Encerre o app antes de removê-lo.",
                                                           en: "Quit the app before removing it.").localized)
        }
        var ancestor = root
        var volumeInfo = stat()
        while lstat(ancestor.path, &volumeInfo) != 0 {
            let missing = errno == ENOENT
            let parent = ancestor.deletingLastPathComponent()
            guard missing, parent.path != ancestor.path else {
                throw BackendError.unsupported(LocalizedText(ptBR: "A pasta de quarentena está indisponível.",
                                                            en: "The quarantine folder is unavailable.").localized)
            }
            ancestor = parent
        }
        guard volumeInfo.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
              volumeInfo.st_dev == identity.device,
              access(ancestor.path, W_OK | X_OK) == 0,
              access(url.deletingLastPathComponent().path, W_OK | X_OK) == 0 else {
            throw BackendError.unsupported(LocalizedText(ptBR: "A remoção exige acesso de gravação às duas pastas no mesmo volume.",
                                                        en: "Removal requires write access to both folders on the same volume.").localized)
        }
    }

    public func move(_ originalPath: String, id: String = UUID().uuidString) throws -> String {
        try move(originalPath, id: id, application: nil)
    }

    func move(_ originalPath: String, id: String, application: ApplicationIdentity?) throws -> String {
        guard let uuid = UUID(uuidString: id) else { throw BackendError.notFound(id) }
        let id = uuid.uuidString
        let path = try pathPolicy.validateForRemoval(originalPath)
        if let application { try checkApplicationRemoval(at: path, identity: application) }
        let info = try ownedItem(at: path)
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        _ = try ownedItem(at: root.path)
        let dir = root.appendingPathComponent(id, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let entry = Entry(id: id, originalPath: path, date: Date(), size: Int64(info.st_size))
        do {
            try JSONEncoder().encode(entry).write(to: dir.appendingPathComponent("entry.json"), options: .atomic)
            if let application, Self.applicationIdentity(at: URL(fileURLWithPath: path)) != application {
                throw BackendError.commandFailed(LocalizedText(ptBR: "O app mudou durante a remoção. Atualize o inventário.",
                                                               en: "The app changed during removal. Refresh the inventory.").localized)
            }
            try renameExclusively(path, dir.appendingPathComponent("item").path)
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
        return id
    }

    public func restore(id: String, to originalPath: String) throws {
        let path = try pathPolicy.validateForRestore(originalPath)
        guard let uuid = UUID(uuidString: id), contains(id: uuid.uuidString, originalPath: path) else {
            throw BackendError.notFound(id)
        }
        let dir = root.appendingPathComponent(uuid.uuidString, isDirectory: true)
        let item = dir.appendingPathComponent("item")
        _ = try ownedItem(at: item.path)
        try renameExclusively(item.path, path)
        try? fm.removeItem(at: dir)
    }

    func contains(id: String, originalPath: String) -> Bool {
        guard let uuid = UUID(uuidString: id), let entry = entry(uuid), entry.originalPath == originalPath else {
            return false
        }
        return true
    }

    private func entry(_ id: UUID) -> Entry? {
        let dir = root.appendingPathComponent(id.uuidString, isDirectory: true)
        let metadata = dir.appendingPathComponent("entry.json")
        guard (try? ownedItem(at: root.path)) != nil, (try? ownedItem(at: dir.path)) != nil,
              (try? ownedItem(at: dir.appendingPathComponent("item").path)) != nil,
              (try? ownedItem(at: metadata.path)) != nil, let data = try? Data(contentsOf: metadata),
              let entry = try? JSONDecoder().decode(Entry.self, from: data), entry.id == id.uuidString else { return nil }
        return entry
    }

    private func ownedItem(at path: String) throws -> stat {
        var info = stat()
        guard lstat(path, &info) == 0 else { throw BackendError.notFound(path) }
        let type = info.st_mode & mode_t(S_IFMT)
        guard info.st_uid == geteuid(), type == mode_t(S_IFREG) || type == mode_t(S_IFDIR) else {
            throw BackendError.unsupported("item de outro usuário ou de tipo não permitido: \(path)")
        }
        return info
    }

    private func renameExclusively(_ source: String, _ destination: String) throws {
        // A renomeação falha entre volumes e se já existir qualquer item no destino.
        guard renamex_np(source, destination, UInt32(RENAME_EXCL)) == 0 else {
            let error = POSIXErrorCode(rawValue: errno) ?? .EIO
            throw POSIXError(error)
        }
    }

    public func entries() -> [Entry] {
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return dirs.compactMap { UUID(uuidString: $0.lastPathComponent) }.compactMap(entry).sorted { $0.date > $1.date }
    }
}
