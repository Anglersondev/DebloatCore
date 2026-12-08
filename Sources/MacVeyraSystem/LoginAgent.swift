import Darwin
import Foundation
import MacVeyraCore

/// Agente de login opcional que roda `debloatcore reapply` ao iniciar a sessão.
/// Fica em ~/Library/LaunchAgents, roda como o próprio usuário (nunca root) e
/// só reaplica desativações do domínio do usuário registradas no diário.
public enum LoginAgent {
    public static let label = "com.anglersondev.debloatcore.keep-profile"

    public enum Status: Equatable, Sendable {
        case notInstalled
        case installed(helper: String)
        case needsUpdate(helper: String)
        /// O plist existe, mas o helper que ele chama não existe mais (app movido ou apagado).
        case broken(helper: String)
    }

    public static func plistURL(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    public static var logURL: URL {
        AppIdentity.supportDirectory().appendingPathComponent("keep-profile.log")
    }

    /// Helper de linha de comando dentro do pacote do app, quando existe.
    public static func bundledHelper(bundle: Bundle = .main) -> URL? {
        let candidates = [
            bundle.bundleURL.appendingPathComponent("Contents/Helpers/\(AppIdentity.name)"),
            bundle.executableURL?.deletingLastPathComponent().appendingPathComponent(AppIdentity.name),
            bundle.executableURL?.deletingLastPathComponent().appendingPathComponent("debloatcore"),
        ].compactMap { $0 }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    public static func status(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Status {
        guard let data = try? Data(contentsOf: plistURL(home: home)),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let args = plist["ProgramArguments"] as? [String], let helper = args.first
        else { return .notInstalled }
        if (plist["AssociatedBundleIdentifiers"] as? [String]) != [AppIdentity.bundleIdentifier] {
            return .needsUpdate(helper: helper)
        }
        return FileManager.default.isExecutableFile(atPath: helper) ? .installed(helper: helper) : .broken(helper: helper)
    }

    public static func plist(helper: URL) -> [String: Any] {
        [
            "Label": label,
            "AssociatedBundleIdentifiers": [AppIdentity.bundleIdentifier],
            "ProgramArguments": [helper.path, "reapply", "--apply"],
            "RunAtLoad": true,
            "ProcessType": "Background",
            "LowPriorityIO": true,
            "Nice": 10,
            "StandardOutPath": logURL.path,
            "StandardErrorPath": logURL.path,
        ]
    }

    /// Grava o plist e o carrega na sessão atual (o que já roda a verificação uma vez).
    public static func install(helper: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        guard geteuid() != 0 else { throw BackendError.unsupported("instale o agente com sua conta de usuário") }
        guard FileManager.default.isExecutableFile(atPath: helper.path) else {
            throw BackendError.commandFailed("helper não encontrado em \(helper.path)")
        }
        if try helper.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly == true {
            throw BackendError.commandFailed(LocalizedText(
                ptBR: "Copie o DebloatCore para Aplicativos antes de configurar o item em segundo plano.",
                en: "Copy DebloatCore to Applications before setting up the background item."
            ).localized)
        }
        let url = plistURL(home: home)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: plist(helper: helper), format: .xml, options: 0)
        _ = try? ProcessRunner.run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        try data.write(to: url, options: .atomic)
        let out = try ProcessRunner.run("/bin/launchctl", ["bootstrap", "gui/\(getuid())", url.path])
        // 5 (EIO) e 17 (EEXIST) aparecem quando o serviço já estava carregado: o plist novo vale no próximo login.
        guard out.status == 0 || out.status == 5 || out.status == 17 else {
            throw BackendError.commandFailed("launchctl bootstrap: \(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }

    /// Descarrega e apaga o plist. As desativações já feitas continuam no diário e podem ser restauradas.
    public static func uninstall(home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        _ = try? ProcessRunner.run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        let url = plistURL(home: home)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    /// Últimas linhas do registro do agente.
    public static func recentLog(lines: Int = 20) -> [String] {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return [] }
        return Array(text.split(separator: "\n").suffix(lines).map(String.init))
    }
}
