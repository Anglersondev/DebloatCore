import CryptoKit
import Foundation

/// Como um perfil pode ser instalado e o que cada forma garante (seção 10).
public enum ProfileDeployment: String, Codable, Sendable, CaseIterable {
    /// Instalação manual: abrir o arquivo e aprovar em Ajustes do Sistema.
    case manual
    /// Via MDM (inscrição de dispositivo ou do usuário).
    case mdm
    /// Dispositivo supervisionado (ABM/ASM).
    case supervised
    /// Gerenciamento declarativo (DDM).
    case declarative

    public var title: LocalizedText {
        switch self {
        case .manual: return LocalizedText(ptBR: "Instalação manual", en: "Manual install")
        case .mdm: return LocalizedText(ptBR: "MDM", en: "MDM")
        case .supervised: return LocalizedText(ptBR: "Dispositivo supervisionado", en: "Supervised device")
        case .declarative: return LocalizedText(ptBR: "Gerenciamento declarativo", en: "Declarative management")
        }
    }
}

/// Pedido de perfil montado pelo usuário no MobileConfig Studio.
public struct MobileConfigRequest: Codable, Hashable, Sendable {
    public var displayName: String
    /// Parte final do identificador (`<prefixo>.<slug>`). Estável entre gerações
    /// para que a reinstalação atualize o perfil em vez de duplicá-lo.
    public var slug: String
    public var organization: String
    /// Recursos de IA desligados. Vazio deixa a Apple Intelligence intacta.
    public var disabledAIFeatures: Set<String>
    /// Ajustes cujas restrições e preferências forçadas entram no perfil.
    public var tweaks: Set<String>
    /// Bloqueia novos downloads de modelos removidos (técnica experimental).
    public var blockModelDownloads: Bool
    public var removalDisallowed: Bool

    public init(displayName: String = "MacVeyra", slug: String = "default", organization: String = AppIdentity.name,
                disabledAIFeatures: Set<String> = [], tweaks: Set<String> = [], blockModelDownloads: Bool = false,
                removalDisallowed: Bool = false) {
        self.displayName = displayName
        self.slug = slug
        self.organization = organization
        self.disabledAIFeatures = disabledAIFeatures
        self.tweaks = tweaks
        self.blockModelDownloads = blockModelDownloads
        self.removalDisallowed = removalDisallowed
    }

    public var identifier: String { "\(AppIdentity.profileIdentifierPrefix).\(slug)" }
}

public enum MobileConfigError: Error, CustomStringConvertible, Equatable {
    case invalidSlug(String)
    case invalidName
    case unknownFeature(String)
    case unknownTweak(String)
    case empty

    public var description: String {
        switch self {
        case .invalidSlug(let s): return "Identificador inválido: \(s). Use letras, números, ponto e hífen."
        case .invalidName: return "Dê um nome ao perfil."
        case .unknownFeature(let f): return "Recurso desconhecido: \(f)"
        case .unknownTweak(let t): return "Ajuste desconhecido: \(t)"
        case .empty: return "O perfil não tem nenhuma restrição. Escolha ao menos um item."
        }
    }
}

/// Resultado da geração: o arquivo e um resumo legível das restrições.
public struct MobileConfigOutput: Sendable {
    public var data: Data
    public var identifier: String
    public var restrictions: [String: Bool]
    public var forcedPreferences: [String: [String: PreferenceValue]]
    public var summary: [String]
    public var xml: String { String(decoding: data, as: UTF8.self) }
}

/// Gera perfis `.mobileconfig` localmente, com identificadores e UUIDs
/// determinísticos (o mesmo pedido gera o mesmo arquivo).
public struct MobileConfigBuilder: Sendable {
    public var catalog: Catalog
    public var macOS: MacOSVersion

    public init(catalog: Catalog, macOS: MacOSVersion = .current) {
        self.catalog = catalog
        self.macOS = macOS
    }

    public func build(_ req: MobileConfigRequest) throws -> MobileConfigOutput {
        guard !req.displayName.trimmingCharacters(in: .whitespaces).isEmpty else { throw MobileConfigError.invalidName }
        guard OperationValidator.isValidLabel(req.slug) else { throw MobileConfigError.invalidSlug(req.slug) }

        var restrictions: [String: Bool] = [:]
        var forced: [String: [String: PreferenceValue]] = [:]
        var summary: [String] = []

        for id in req.disabledAIFeatures.sorted() {
            guard let f = catalog.aiFeature(id: id) else { throw MobileConfigError.unknownFeature(id) }
            guard f.isAvailable(on: macOS) else { continue }
            for key in f.restrictions { restrictions[key] = false }
            for p in f.forcedPreferences { forced[p.domain, default: [:]][p.key] = p.value }
            summary.append(f.title.localized)
        }
        if req.blockModelDownloads && !req.disabledAIFeatures.isEmpty {
            let kept = Set(catalog.aiFeatures.map(\.id)).subtracting(req.disabledAIFeatures)
            let block = catalog.aiDownloadBlock
            for set in catalog.modelSetsRemovable(keeping: kept, on: macOS) {
                forced[block.domain, default: [:]][block.keyPrefix + set.assetType] = .string(block.blockedURL)
                summary.append("Bloquear download: \(set.title.localized) (experimental)")
            }
        }
        for id in req.tweaks.sorted() {
            guard let t = catalog.tweak(id: id) else { throw MobileConfigError.unknownTweak(id) }
            guard t.isAvailable(on: macOS) else { continue }
            var used = false
            for change in t.changes {
                switch change {
                case .restriction(let key): restrictions[key] = false; used = true
                case .managedPreference(let d, let k, let v): forced[d, default: [:]][k] = v; used = true
                case .preference: break
                }
            }
            if used { summary.append(t.title.localized) }
        }
        guard !restrictions.isEmpty || !forced.isEmpty else { throw MobileConfigError.empty }

        let root = req.identifier
        var content: [[String: Any]] = []
        if !restrictions.isEmpty {
            var p = payload(type: "com.apple.applicationaccess", id: root + ".restrictions", name: "Restrições")
            for (k, v) in restrictions { p[k] = v }
            content.append(p)
        }
        for domain in forced.keys.sorted() {
            var settings: [String: Any] = [:]
            for (k, v) in forced[domain]! { if let o = v.plistObject { settings[k] = o } }
            var p = payload(type: "com.apple.ManagedClient.preferences", id: root + ".preferences." + domain,
                            name: "Preferências: \(domain)")
            p["PayloadContent"] = [domain: ["Forced": [["mcx_preference_settings": settings]]]]
            content.append(p)
        }
        let profile: [String: Any] = [
            "PayloadType": "Configuration",
            "PayloadVersion": 1,
            "PayloadIdentifier": root,
            "PayloadUUID": Self.uuid(root),
            "PayloadDisplayName": req.displayName,
            "PayloadDescription": "Gerado localmente pelo \(AppIdentity.name). Remova o perfil em Ajustes do Sistema para desfazer.",
            "PayloadOrganization": req.organization,
            "PayloadScope": "System",
            "PayloadRemovalDisallowed": req.removalDisallowed,
            "PayloadContent": content,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
        return MobileConfigOutput(data: data, identifier: root, restrictions: restrictions,
                                  forcedPreferences: forced, summary: summary)
    }

    private func payload(type: String, id: String, name: String) -> [String: Any] {
        ["PayloadType": type, "PayloadVersion": 1, "PayloadIdentifier": id,
         "PayloadUUID": Self.uuid(id), "PayloadDisplayName": name]
    }

    /// UUID versão 5 (SHA-1, namespace próprio) a partir do identificador.
    public static func uuid(_ name: String) -> String {
        let namespace: [UInt8] = [0x6d, 0x61, 0x63, 0x76, 0x65, 0x79, 0x72, 0x61,
                                  0x2d, 0x70, 0x72, 0x6f, 0x66, 0x69, 0x6c, 0x65] // "macveyra-profile"
        var hasher = Insecure.SHA1()
        hasher.update(data: namespace)
        hasher.update(data: Data(name.utf8))
        var bytes = Array(hasher.finalize().prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let u = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
        return u.uuidString
    }

    /// Instruções de instalação manual, exibidas junto da exportação.
    public static let installInstructions = LocalizedText(
        ptBR: """
        1. Dê dois cliques no arquivo .mobileconfig baixado.
        2. Abra Ajustes do Sistema › Geral › Gerenciamento de Dispositivos (ou Privacidade e Segurança › Perfis).
        3. Selecione o perfil, revise as restrições e clique em Instalar.
        Para desfazer, remova o perfil no mesmo lugar. Algumas restrições só têm efeito em Macs gerenciados por MDM ou supervisionados; o MacVeyra indica quais ainda não foram validadas em instalação manual.
        """,
        en: """
        1. Double-click the downloaded .mobileconfig file.
        2. Open System Settings › General › Device Management (or Privacy & Security › Profiles).
        3. Select the profile, review the restrictions and click Install.
        To undo, remove the profile in the same place. Some restrictions only take effect on MDM-managed or supervised Macs; MacVeyra marks which ones are not yet validated for manual install.
        """)
}
