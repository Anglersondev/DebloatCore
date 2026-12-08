import Foundation

public enum ValidationError: Error, Equatable, CustomStringConvertible {
    case invalidLabel(String)
    case invalidDomain(String)
    case invalidKey(String)
    case invalidValue(String)
    case pathRejected(String, reason: String)
    case protectedService(String)

    public var description: String {
        switch self {
        case .invalidLabel(let l): return "Rótulo launchd inválido: \(l)"
        case .invalidDomain(let d): return "Domínio de preferências inválido: \(d)"
        case .invalidKey(let k): return "Chave de preferência inválida: \(k)"
        case .invalidValue(let v): return "Valor inválido: \(v)"
        case .pathRejected(let p, let r): return "Caminho recusado (\(r)): \(p)"
        case .protectedService(let l): return "Serviço protegido, não pode ser desativado: \(l)"
        }
    }
}

/// Valida parâmetros de cada operação antes do planejamento e de novo antes da
/// execução (o helper repete a mesma validação do lado privilegiado).
public struct OperationValidator: Sendable {
    public var pathPolicy: PathPolicy
    public var protectedLabels: Set<String>

    public init(pathPolicy: PathPolicy, protectedLabels: Set<String> = ProtectedServices.labels) {
        self.pathPolicy = pathPolicy
        self.protectedLabels = protectedLabels
    }

    public static func isValidLabel(_ s: String) -> Bool {
        guard (1...255).contains(s.utf8.count), !s.hasPrefix("."), !s.hasPrefix("-") else { return false }
        return s.unicodeScalars.allSatisfy { CharacterSet.launchdLabelAllowed.contains($0) }
    }

    public static func isValidPreferenceDomain(_ s: String) -> Bool {
        if s == ".GlobalPreferences" || s == "NSGlobalDomain" { return true }
        guard (1...255).contains(s.utf8.count), !s.hasPrefix("."), !s.hasPrefix("-"),
              !s.contains("..") else { return false }
        return s.unicodeScalars.allSatisfy { CharacterSet.launchdLabelAllowed.contains($0) }
    }

    public static func isValidPreferenceKey(_ s: String) -> Bool {
        guard (1...255).contains(s.utf8.count) else { return false }
        return !s.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    public func validate(_ op: SystemOperation) throws {
        _ = try validatedOperation(op)
    }

    /// A operação retornada é a mesma que deve ser entregue ao backend e ao diário.
    public func validatedOperation(_ op: SystemOperation) throws -> SystemOperation {
        switch op {
        case .disableService(let label, _):
            guard Self.isValidLabel(label) else { throw ValidationError.invalidLabel(label) }
            if protectedLabels.contains(label) { throw ValidationError.protectedService(label) }
        case .enableService(let label, _):
            guard Self.isValidLabel(label) else { throw ValidationError.invalidLabel(label) }
        case .setPreference(let t, let v):
            guard Self.isValidPreferenceDomain(t.domain) else { throw ValidationError.invalidDomain(t.domain) }
            guard Self.isValidPreferenceKey(t.key) else { throw ValidationError.invalidKey(t.key) }
            if case .string(let s) = v, s.utf8.count > 4096 || s.contains("\0") {
                throw ValidationError.invalidValue("texto longo demais ou com NUL")
            }
            if case .double(let d) = v, !d.isFinite { throw ValidationError.invalidValue("número não finito") }
            if t.domain == "NSGlobalDomain" {
                return .setPreference(PreferenceTarget(domain: ".GlobalPreferences", key: t.key, scope: t.scope), v)
            }
        case .quarantine(let path):
            return .quarantine(path: try pathPolicy.validateForRemoval(path))
        case .quarantineApplication(let path, let identity):
            let bundleID = identity.bundleIdentifier.lowercased()
            guard Self.isValidLabel(bundleID), bundleID != "com.apple", !bundleID.hasPrefix("com.apple."),
                  bundleID != AppIdentity.bundleIdentifier.lowercased() else {
                throw ValidationError.invalidValue("app protegido: \(identity.bundleIdentifier)")
            }
            return .quarantineApplication(path: try pathPolicy.validateForApplicationRemoval(path), identity: identity)
        case .setExtension(let id, _):
            guard Self.isValidLabel(id) else { throw ValidationError.invalidLabel(id) }
        case .restoreFromQuarantine(let id, let path):
            guard let uuid = UUID(uuidString: id) else { throw ValidationError.invalidValue("id de quarentena") }
            return .restoreFromQuarantine(entryID: uuid.uuidString, originalPath: try pathPolicy.validateForRestore(path))
        }
        return op
    }
}

extension CharacterSet {
    static let launchdLabelAllowed: CharacterSet = {
        var s = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        s.insert(charactersIn: "._-")
        return s
    }()
}

/// Serviços que nenhum catálogo, perfil ou importação consegue desativar,
/// mesmo no perfil Extreme. Segurança, energia, térmico, atualização e login.
public enum ProtectedServices {
    public static let labels: Set<String> = [
        "com.apple.WindowServer",
        "com.apple.loginwindow",
        "com.apple.securityd",
        "com.apple.trustd",
        "com.apple.syspolicyd",
        "com.apple.XprotectFramework.PluginService",
        "com.apple.XProtect.daemon.scan",
        "com.apple.MRTd",
        "com.apple.tccd",
        "com.apple.tccd.system",
        "com.apple.powerd",
        "com.apple.thermalmonitord",
        "com.apple.softwareupdated",
        "com.apple.mobileassetd",
        "com.apple.kernelmanagerd",
        "com.apple.opendirectoryd",
        "com.apple.configd",
        "com.apple.mDNSResponder",
        "com.apple.coreservicesd",
        "com.apple.launchservicesd",
        "com.apple.diskarbitrationd",
        "com.apple.FileVault",
        "com.apple.apfsd",
        "com.apple.endpointsecurityd",
        "com.apple.sandboxd",
        "com.apple.amfid",
        "com.apple.logd",
        "com.apple.notifyd",
        "com.apple.distnoted.xpc.daemon",
        "com.apple.cfprefsd.xpc.daemon",
        "com.apple.cfprefsd.xpc.agent",
        "com.apple.Dock.agent",
        "com.apple.Finder",
        "com.apple.SystemUIServer.agent",
    ]
}
