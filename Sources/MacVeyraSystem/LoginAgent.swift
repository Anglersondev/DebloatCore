import Darwin
import Foundation
import MacVeyraCore
import ServiceManagement

/// Agente de login opcional que roda `DebloatCore reapply` ao iniciar a sessão.
/// Vem dentro do app (Contents/Library/LaunchAgents) e é registrado pelo
/// SMAppService, então aparece em Itens de Início com o nome e o ícone do
/// DebloatCore. Roda como o próprio usuário (nunca root) e só reaplica
/// desativações do domínio do usuário registradas no diário.
public enum LoginAgent {
    public static let label = "com.anglersondev.debloatcore.keep-profile"
    public static let plistName = "\(label).plist"

    public enum Status: Equatable, Sendable {
        case notInstalled
        case installed
        /// Registrado, mas desligado em Ajustes do Sistema › Itens de Início.
        case requiresApproval
        /// Este processo não está dentro do DebloatCore.app, que é quem traz o agente.
        case unavailable
    }

    public static var logURL: URL {
        AppIdentity.supportDirectory().appendingPathComponent("keep-profile.log")
    }

    /// Plist do agente antigo, gravado direto em ~/Library/LaunchAgents. Ele
    /// aparecia sem nome e sem ícone em Itens de Início; só é lido para migrar.
    public static func legacyPlistURL(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/LaunchAgents/\(plistName)")
    }

    private static var service: SMAppService { SMAppService.agent(plistName: plistName) }

    private static func bundlesAgent(_ bundle: Bundle = .main) -> Bool {
        FileManager.default.fileExists(
            atPath: bundle.bundleURL.appendingPathComponent("Contents/Library/LaunchAgents/\(plistName)").path)
    }

    public static func status() -> Status {
        guard bundlesAgent() else { return .unavailable }
        switch service.status {
        case .enabled: return .installed
        case .requiresApproval: return .requiresApproval
        default: return .notInstalled
        }
    }

    /// Registra o agente do pacote (o macOS já roda a verificação uma vez).
    public static func install() throws {
        guard geteuid() != 0 else { throw BackendError.unsupported("ligue o agente com sua conta de usuário") }
        guard bundlesAgent() else {
            throw BackendError.commandFailed(LocalizedText(
                ptBR: "Ligue pelo DebloatCore.app.", en: "Turn this on from DebloatCore.app.").localized)
        }
        if try Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly == true {
            throw BackendError.commandFailed(LocalizedText(
                ptBR: "Copie o DebloatCore para Aplicativos antes de configurar o item em segundo plano.",
                en: "Copy DebloatCore to Applications before setting up the background item."
            ).localized)
        }
        try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        removeLegacy()
        guard service.status != .enabled else { return }
        try service.register()
    }

    /// Tira o registro. As desativações já feitas continuam no diário e podem ser restauradas.
    public static func uninstall() throws {
        removeLegacy()
        guard bundlesAgent(), service.status != .notRegistered, service.status != .notFound else { return }
        try service.unregister()
    }

    /// Troca o agente antigo, sem nome nem ícone, pelo do pacote, mantendo a
    /// escolha do usuário. Roda ao abrir o app; sem agente antigo, não faz nada.
    public static func migrateLegacyIfNeeded() {
        guard FileManager.default.fileExists(atPath: legacyPlistURL().path), bundlesAgent() else { return }
        try? install()
    }

    public static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// O agente do pacote não tem caminho fixo de registro: o próprio
    /// `reapply --log` manda a saída para o arquivo.
    public static func redirectOutputToLog() {
        let url = logURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, size > 256_000 {
            try? Data().write(to: url)
        }
        guard freopen(url.path, "a", stdout) != nil else { return }
        _ = freopen(url.path, "a", stderr)
        setvbuf(stdout, nil, _IOLBF, 0)
    }

    /// Últimas linhas do registro do agente.
    public static func recentLog(lines: Int = 20) -> [String] {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return [] }
        return Array(text.split(separator: "\n").suffix(lines).map(String.init))
    }

    private static func removeLegacy() {
        let url = legacyPlistURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        _ = try? ProcessRunner.run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        try? FileManager.default.removeItem(at: url)
    }

    /// Linha de comando do app: `DebloatCoreApp --keep-profile on|off|status`.
    /// O SMAppService só registra a partir do próprio app, então o CLI chama
    /// este caminho em vez de gravar um plist solto.
    public static func runCommand(_ argument: String?) -> Int32 {
        do {
            switch argument {
            case "on":
                try install()
            case "off":
                try uninstall()
            default:
                break
            }
        } catch {
            FileHandle.standardError.write(Data("erro: \(error)\n".utf8))
            return 1
        }
        switch status() {
        case .installed: print("Ligado: aparece como DebloatCore em Itens de Início.")
        case .notInstalled: print("Desligado.")
        case .requiresApproval: print("Ligado, mas desativado em Ajustes do Sistema › Geral › Itens de Início.")
        case .unavailable: print("Indisponível: rode pelo DebloatCore.app.")
        }
        recentLog(lines: 10).forEach { print("  \($0)") }
        return 0
    }
}
