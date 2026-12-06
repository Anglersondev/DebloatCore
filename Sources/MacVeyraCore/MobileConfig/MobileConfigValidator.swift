import CoreFoundation
import Foundation

public struct MobileConfigIssue: Hashable, Sendable, CustomStringConvertible {
    public enum Severity: String, Sendable { case error, warning }
    public var severity: Severity
    public var message: String
    public var description: String { "[\(severity.rawValue)] \(message)" }
}

/// Valida a estrutura de um perfil antes da exportação ou de uma importação.
public enum MobileConfigValidator {
    static let knownPayloadTypes: Set<String> = ["com.apple.applicationaccess", "com.apple.ManagedClient.preferences"]

    public static func validate(_ data: Data) -> [MobileConfigIssue] {
        var issues: [MobileConfigIssue] = []
        func err(_ m: String) { issues.append(MobileConfigIssue(severity: .error, message: m)) }
        func warn(_ m: String) { issues.append(MobileConfigIssue(severity: .warning, message: m)) }

        guard let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let root = obj as? [String: Any] else {
            err("O arquivo não é uma property list válida.")
            return issues
        }
        if root["PayloadType"] as? String != "Configuration" { err("PayloadType raiz deve ser Configuration.") }
        if root["PayloadVersion"] as? Int != 1 { err("PayloadVersion raiz deve ser 1.") }
        guard let rootID = root["PayloadIdentifier"] as? String, !rootID.isEmpty else {
            err("PayloadIdentifier ausente.")
            return issues
        }
        var uuids = Set<UUID>()
        var ids: Set<String> = [rootID]
        if let u = root["PayloadUUID"] as? String, let uuid = UUID(uuidString: u) {
            uuids.insert(uuid)
        } else { err("PayloadUUID raiz inválido.") }
        if (root["PayloadDisplayName"] as? String)?.isEmpty ?? true { warn("Perfil sem nome de exibição.") }
        guard let content = root["PayloadContent"] as? [[String: Any]], !content.isEmpty else {
            err("PayloadContent vazio.")
            return issues
        }
        for (i, p) in content.enumerated() {
            let type = p["PayloadType"] as? String ?? ""
            if !knownPayloadTypes.contains(type) { warn("Payload \(i): tipo \(type) não é gerado pelo DebloatCore.") }
            if p["PayloadVersion"] as? Int != 1 { err("Payload \(i): PayloadVersion deve ser 1.") }
            if let id = p["PayloadIdentifier"] as? String, !id.isEmpty {
                if !ids.insert(id).inserted { err("Payload \(i): identificador repetido \(id).") }
                if !id.hasPrefix(rootID + ".") { warn("Payload \(i): identificador fora do prefixo do perfil.") }
            } else { err("Payload \(i): PayloadIdentifier ausente.") }
            if let u = p["PayloadUUID"] as? String, let uuid = UUID(uuidString: u) {
                if !uuids.insert(uuid).inserted { err("Payload \(i): UUID repetido.") }
            } else { err("Payload \(i): PayloadUUID inválido.") }
            if type == "com.apple.applicationaccess" {
                for (k, v) in p where !k.hasPrefix("Payload") {
                    let isBool = (v as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
                    if !isBool {
                        err("Restrição \(k) deve ser booleana.")
                    }
                }
            }
            if type == "com.apple.ManagedClient.preferences" {
                guard let pc = p["PayloadContent"] as? [String: Any], !pc.isEmpty else {
                    err("Payload \(i): preferências gerenciadas sem conteúdo.")
                    continue
                }
                for (domain, v) in pc {
                    guard let d = v as? [String: Any], let forced = d["Forced"] as? [[String: Any]],
                          forced.first?["mcx_preference_settings"] is [String: Any] else {
                        err("Payload \(i): estrutura Forced/mcx_preference_settings inválida em \(domain).")
                        continue
                    }
                }
            }
        }
        return issues
    }

    /// Diferenças entre dois perfis (restrições e preferências), para a tela de comparação.
    public static func compare(_ a: MobileConfigOutput, _ b: MobileConfigOutput) -> (onlyA: [String], onlyB: [String], changed: [String]) {
        func flatten(_ o: MobileConfigOutput) -> [String: String] {
            var m: [String: String] = [:]
            for (k, v) in o.restrictions { m["restriction:\(k)"] = String(v) }
            for (d, kv) in o.forcedPreferences { for (k, v) in kv { m["pref:\(d):\(k)"] = v.description } }
            return m
        }
        let fa = flatten(a), fb = flatten(b)
        let onlyA = fa.keys.filter { fb[$0] == nil }.sorted()
        let onlyB = fb.keys.filter { fa[$0] == nil }.sorted()
        let changed = fa.keys.filter { fb[$0] != nil && fb[$0] != fa[$0] }.sorted()
        return (onlyA, onlyB, changed)
    }
}
