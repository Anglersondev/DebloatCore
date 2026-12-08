import Foundation
import MacVeyraCore

/// Itens de terceiros que iniciam sozinhos e outros pontos de inicialização (categorias do
/// KnockKnock, GPL; implementação própria só com leitura de arquivos e ferramentas públicas).
public struct BackgroundItem: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var label: String
    public var path: String
    public var domain: LaunchdDomainKind
    public var program: String?
    public var runAtLoad: Bool
    public var keepAlive: Bool
    /// O programa que ele chama não existe mais (sobra de app desinstalado).
    public var programMissing: Bool
    public var isUpdater: Bool
    /// LaunchAgents rodam na sua sessão e podem ser desligados sem senha; LaunchDaemons exigem o helper.
    public var userCanDisable: Bool { domain == .user }

    public var friendlyName: String {
        if let program, program.contains(".app/") {
            let app = program.components(separatedBy: ".app/").first.map { ($0 as NSString).lastPathComponent } ?? label
            return app
        }
        return label
    }
}

public struct OtherStartupItem: Identifiable, Hashable, Sendable {
    public enum Category: String, CaseIterable, Sendable {
        case appLoginItem, systemExtension, kernelExtension, spotlightImporter, quickLookPlugin,
             authorizationPlugin, privilegedHelper, cronJob, periodicScript, shellConfig, browserExtension

        public var title: LocalizedText {
            switch self {
            case .appLoginItem: return LocalizedText(ptBR: "Itens de login e de segundo plano dentro de apps", en: "Login and background items inside apps")
            case .systemExtension: return LocalizedText(ptBR: "Extensões do sistema", en: "System extensions")
            case .kernelExtension: return LocalizedText(ptBR: "Extensões de kernel", en: "Kernel extensions")
            case .spotlightImporter: return LocalizedText(ptBR: "Importadores do Spotlight", en: "Spotlight importers")
            case .quickLookPlugin: return LocalizedText(ptBR: "Plug-ins da Visualização Rápida", en: "Quick Look plug-ins")
            case .authorizationPlugin: return LocalizedText(ptBR: "Plug-ins de autorização", en: "Authorization plug-ins")
            case .privilegedHelper: return LocalizedText(ptBR: "Helpers com privilégio de administrador", en: "Privileged helpers")
            case .cronJob: return LocalizedText(ptBR: "Tarefas cron", en: "Cron jobs")
            case .periodicScript: return LocalizedText(ptBR: "Scripts periódicos", en: "Periodic scripts")
            case .shellConfig: return LocalizedText(ptBR: "Arquivos de início do Terminal", en: "Shell startup files")
            case .browserExtension: return LocalizedText(ptBR: "Extensões de navegadores (Chromium)", en: "Browser extensions (Chromium)")
            }
        }
    }
    public var id: String { category.rawValue + ":" + path }
    public var category: Category
    public var name: String
    public var path: String
}

public enum BackgroundItems {
    static let updaterHints = ["update", "updater", "keystone", "autoupdate", "softwareupdate", "upgrade"]

    public static func isUpdater(label: String, program: String?) -> Bool {
        let text = (label + " " + (program ?? "")).lowercased()
        return updaterHints.contains { text.contains($0) }
    }

    /// LaunchAgents e LaunchDaemons de terceiros (fora do macOS e sem prefixo com.apple).
    public static func thirdParty(home: String = NSHomeDirectory()) -> [BackgroundItem] {
        PersistenceProbe.inventory().items.filter { !$0.usesSystemDirectory && !$0.manifest.label.hasPrefix("com.apple.") }.map { item in
            let program = item.manifest.executable
            return BackgroundItem(label: item.manifest.label, path: item.path, domain: item.domain, program: program,
                                  runAtLoad: item.manifest.runAtLoad, keepAlive: item.manifest.keepAlive != .absent,
                                  programMissing: program.map { $0.hasPrefix("/") && !FileManager.default.fileExists(atPath: $0) } ?? false,
                                  isUpdater: isUpdater(label: item.manifest.label, program: program))
        }.sorted { ($0.isUpdater ? 0 : 1, $0.friendlyName.lowercased()) < ($1.isUpdater ? 0 : 1, $1.friendlyName.lowercased()) }
    }

    public static func others(home: String = NSHomeDirectory()) -> [OtherStartupItem] {
        let fm = FileManager.default
        var out: [OtherStartupItem] = []
        func list(_ dir: String) -> [String] { ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).filter { !$0.hasPrefix(".") }.sorted() }
        func bundles(_ dirs: [String], _ ext: String, _ c: OtherStartupItem.Category) {
            for d in dirs { for f in list(d) where ext.isEmpty || f.hasSuffix(ext) { out.append(.init(category: c, name: f, path: d + "/" + f)) } }
        }
        for appDir in ["/Applications", home + "/Applications"] {
            for app in list(appDir) where app.hasSuffix(".app") {
                for sub in ["LoginItems", "LaunchAgents", "LaunchDaemons"] {
                    let dir = "\(appDir)/\(app)/Contents/Library/\(sub)"
                    for f in list(dir) { out.append(.init(category: .appLoginItem, name: "\((app as NSString).deletingPathExtension) › \(f)", path: dir + "/" + f)) }
                }
            }
        }
        bundles(["/Library/SystemExtensions"], "", .systemExtension)
        bundles(["/Library/Extensions"], ".kext", .kernelExtension)
        bundles(["/Library/Spotlight", home + "/Library/Spotlight"], ".mdimporter", .spotlightImporter)
        bundles(["/Library/QuickLook", home + "/Library/QuickLook"], ".qlgenerator", .quickLookPlugin)
        bundles(["/Library/Security/SecurityAgentPlugins"], ".bundle", .authorizationPlugin)
        bundles(["/Library/PrivilegedHelperTools"], "", .privilegedHelper)
        bundles(["/etc/periodic/daily", "/etc/periodic/weekly", "/etc/periodic/monthly", "/usr/local/etc/periodic/daily",
                 "/usr/local/etc/periodic/weekly", "/usr/local/etc/periodic/monthly"], "", .periodicScript)
        // O crontab do usuário fica em área protegida; só a presença é informada.
        if fm.fileExists(atPath: "/usr/lib/cron/tabs/" + NSUserName()) {
            out.append(.init(category: .cronJob, name: "crontab (\(NSUserName()))", path: "/usr/lib/cron/tabs/" + NSUserName()))
        }
        for f in [".zshrc", ".zprofile", ".zshenv", ".zlogin", ".bash_profile", ".bashrc", ".profile"] where fm.fileExists(atPath: home + "/" + f) {
            out.append(.init(category: .shellConfig, name: f, path: home + "/" + f))
        }
        for base in ["Google/Chrome", "BraveSoftware/Brave-Browser", "Microsoft Edge", "Vivaldi", "Arc/User Data"] {
            let root = home + "/Library/Application Support/" + base
            for profile in list(root) where profile == "Default" || profile.hasPrefix("Profile ") {
                let dir = "\(root)/\(profile)/Extensions"
                for id in list(dir) where id.count == 32 {
                    out.append(.init(category: .browserExtension, name: extensionName(dir + "/" + id) ?? id, path: dir + "/" + id))
                }
            }
        }
        return out
    }

    /// Nome legível do manifest da versão mais recente (mensagens `__MSG_` ficam com o id).
    static func extensionName(_ dir: String) -> String? {
        guard let version = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted().last,
              let data = try? Data(contentsOf: URL(fileURLWithPath: "\(dir)/\(version)/manifest.json")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = json["name"] as? String, !name.hasPrefix("__MSG_") else { return nil }
        return name
    }
}
