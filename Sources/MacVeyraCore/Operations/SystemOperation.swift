import Foundation

/// Domínio launchd lógico. O identificador real (`system` ou `gui/<uid>`) é
/// resolvido apenas no momento da execução.
public enum LaunchdDomainKind: String, Codable, Hashable, Sendable, CaseIterable {
    /// LaunchDaemons (`system`). Exige o helper privilegiado.
    case system
    /// LaunchAgents da sessão do usuário (`gui/<uid>`).
    case user

    public func launchctlDomain(uid: UInt32) -> String {
        switch self {
        case .system: return "system"
        case .user: return "gui/\(uid)"
        }
    }
}

/// Onde uma preferência é gravada.
public enum PreferenceScope: String, Codable, Hashable, Sendable {
    /// `~/Library/Preferences/<domínio>.plist` (equivale a `defaults write`).
    case user
    /// `~/Library/Preferences/ByHost/` (equivale a `defaults -currentHost write`).
    case currentHost
    /// `/Library/Preferences/` — exige o helper privilegiado.
    case system
}

public struct PreferenceTarget: Codable, Hashable, Sendable, CustomStringConvertible {
    public var domain: String
    public var key: String
    public var scope: PreferenceScope

    public init(domain: String, key: String, scope: PreferenceScope = .user) {
        self.domain = domain
        self.key = key
        self.scope = scope
    }

    public var description: String {
        let s = scope == .user ? "" : " [\(scope.rawValue)]"
        return "\(domain) \(key)\(s)"
    }
}

public struct ApplicationIdentity: Codable, Hashable, Sendable {
    public let bundleIdentifier: String
    public let device: Int32
    public let inode: UInt64
    public let changeTimeSeconds: Int64
    public let changeTimeNanoseconds: Int64

    public init(bundleIdentifier: String, device: Int32, inode: UInt64,
                changeTimeSeconds: Int64, changeTimeNanoseconds: Int64) {
        self.bundleIdentifier = bundleIdentifier
        self.device = device
        self.inode = inode
        self.changeTimeSeconds = changeTimeSeconds
        self.changeTimeNanoseconds = changeTimeNanoseconds
    }
}

/// Escolha do usuário para uma extensão do PluginKit (`pluginkit -e`).
public enum ExtensionElection: String, Codable, Hashable, Sendable {
    /// Ligada explicitamente.
    case use
    /// Desligada pelo usuário.
    case ignore
    /// Sem escolha: vale o padrão do app.
    case `default`
}

/// Lista fechada de ações que o DebloatCore sabe executar (seção 30).
/// Catálogos, perfis importados e respostas de rede só conseguem produzir
/// valores deste tipo; nenhum deles carrega comandos shell.
public enum SystemOperation: Codable, Hashable, Sendable {
    case disableService(label: String, domain: LaunchdDomainKind)
    case enableService(label: String, domain: LaunchdDomainKind)
    /// Grava um valor. `.absent` remove a chave (restauração de "inexistente").
    case setPreference(PreferenceTarget, PreferenceValue)
    /// Move um item para a quarentena recuperável do DebloatCore.
    case quarantine(path: String)
    /// Desinstalação reversível de um bundle identificado na prévia.
    case quarantineApplication(path: String, identity: ApplicationIdentity)
    /// Devolve um item da quarentena para o caminho original.
    case restoreFromQuarantine(entryID: String, originalPath: String)
    /// Liga, desliga ou devolve ao padrão uma extensão (Finder, Safari, compartilhamento etc.).
    case setExtension(id: String, election: ExtensionElection)

    /// Se a operação precisa de privilégio administrativo (helper XPC).
    public var requiresPrivilege: Bool {
        switch self {
        case .disableService(_, let d), .enableService(_, let d): return d == .system
        case .setPreference(let t, _): return t.scope == .system
        case .quarantine, .quarantineApplication, .restoreFromQuarantine, .setExtension: return false
        }
    }

    var quarantineSourcePath: String? {
        switch self {
        case .quarantine(let path), .quarantineApplication(let path, _): return path
        default: return nil
        }
    }

    /// Chave estável usada pelo diário e pelo detector de conflitos: duas
    /// operações com a mesma chave mexem na mesma coisa.
    public var subjectKey: String {
        switch self {
        case .disableService(let l, let d), .enableService(let l, let d):
            return "launchd:\(d.rawValue):\(l)"
        case .setPreference(let t, _):
            return "pref:\(t.scope.rawValue):\(t.domain):\(t.key)"
        case .quarantine(let p), .quarantineApplication(let p, _):
            return "file:\(p)"
        case .restoreFromQuarantine(_, let p):
            return "file:\(p)"
        case .setExtension(let id, _):
            return "pluginkit:\(id)"
        }
    }

    /// Comando equivalente, somente para exibição na prévia. Nunca é executado
    /// como texto: o backend monta argumentos separados.
    public var displayCommand: String {
        switch self {
        case .disableService(let l, let d):
            let dom = d == .system ? "system" : "gui/$UID"
            return "launchctl disable \(dom)/\(l)"
        case .enableService(let l, let d):
            let dom = d == .system ? "system" : "gui/$UID"
            return "launchctl enable \(dom)/\(l)"
        case .setPreference(let t, let v):
            let host = t.scope == .currentHost ? " -currentHost" : ""
            let sudo = t.scope == .system ? "sudo " : ""
            let dom = t.scope == .system ? "/Library/Preferences/\(t.domain)" : t.domain
            if v == .absent { return "\(sudo)defaults\(host) delete \(dom) \"\(t.key)\"" }
            return "\(sudo)defaults\(host) write \(dom) \"\(t.key)\" \(Self.defaultsFlag(v)) \(v)"
        case .quarantine(let p):
            return "mover para a quarentena do DebloatCore: \(p)"
        case .quarantineApplication(let path, _):
            return LocalizedText(ptBR: "Mover para quarentena: \(path)", en: "Move to quarantine: \(path)").localized
        case .restoreFromQuarantine(_, let p):
            return "restaurar da quarentena para \(p)"
        case .setExtension(let id, let e):
            return "pluginkit -e \(e.rawValue) -i \(id)"
        }
    }

    private static func defaultsFlag(_ v: PreferenceValue) -> String {
        switch v {
        case .bool: return "-bool"
        case .int: return "-int"
        case .double: return "-float"
        case .string: return "-string"
        case .absent: return ""
        }
    }
}
