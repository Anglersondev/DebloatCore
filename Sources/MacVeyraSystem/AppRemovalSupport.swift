import AppKit
import Foundation
import MacVeyraCore

/// Apoio ao desinstalador: arquivos do app, encerramento e posse de apps instalados pelo sistema.
public enum AppRemovalSupport {
    public struct Leftover: Sendable, Hashable {
        public var path: String
        public var bytes: Int64
        /// Encontrado só pelo nome do app (sem o identificador). Fica desmarcado por padrão,
        /// porque outra ferramenta pode usar uma pasta com o mesmo nome.
        public var byNameOnly: Bool
    }

    /// Arquivos do app nas pastas da conta do usuário. Pelo identificador exato e, à parte,
    /// pastas com exatamente o nome do app em Application Support, Caches e Logs.
    public static func leftovers(bundleID: String, appName: String? = nil, home: String = NSHomeDirectory()) -> [Leftover] {
        guard OperationValidator.isValidPreferenceDomain(bundleID), !bundleID.hasPrefix("."),
              bundleID != "NSGlobalDomain", bundleID.contains(".") else { return [] }
        let lib = home + "/Library/"
        var candidates: [(String, Bool)] = [
            "Caches/\(bundleID)", "Logs/\(bundleID)", "Preferences/\(bundleID).plist",
            "Application Support/\(bundleID)", "Containers/\(bundleID)", "Saved Application State/\(bundleID).savedState",
            "HTTPStorages/\(bundleID)", "HTTPStorages/\(bundleID).binarycookies", "WebKit/\(bundleID)",
        ].map { (lib + $0, false) }
        if let name = appName?.trimmingCharacters(in: .whitespaces), name.count >= 3, !name.contains("/"),
           !name.hasPrefix("."), name.lowercased() != "apple" {
            for folder in ["Application Support", "Caches", "Logs"] {
                let dir = lib + folder
                for entry in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
                where entry.caseInsensitiveCompare(name) == .orderedSame {
                    candidates.append((dir + "/" + entry, true))
                }
            }
        }
        var out: [Leftover] = []
        var seen = Set<String>()
        for (path, byName) in candidates where seen.insert(path).inserted {
            var info = stat()
            guard lstat(path, &info) == 0, info.st_uid == geteuid() else { continue }
            out.append(Leftover(path: path, bytes: CacheCleaner.allocatedSize(path), byNameOnly: byName))
        }
        return out
    }

    /// `true` se o pacote do app pertence a outra conta (normalmente root, em apps da App Store
    /// ou instalados por pacote). Nesse caso o macOS pede autorização para mudar o dono.
    public static func needsOwnership(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && info.st_uid != geteuid()
    }

    public enum FinderTrashError: Error, CustomStringConvertible {
        case notAnApp
        case cancelled
        case automationDenied
        case failed(String)
        case trashNotEmptied(String)

        public var description: String {
            switch self {
            case .notAnApp:
                return LocalizedText(ptBR: "Só apps na pasta Aplicativos podem ir para a Lixeira por aqui.",
                                     en: "Only apps in the Applications folder can be moved to the Trash here.").localized
            case .cancelled:
                return LocalizedText(ptBR: "Você cancelou. Nada foi apagado.",
                                     en: "You cancelled. Nothing was removed.").localized
            case .automationDenied:
                return LocalizedText(ptBR: "O macOS não deixou o DebloatCore pedir ao Finder. Libere em Ajustes do Sistema › Privacidade e Segurança › Automação.",
                                     en: "macOS didn't let DebloatCore ask Finder. Allow it in System Settings › Privacy & Security › Automation.").localized
            case .trashNotEmptied(let detail):
                return LocalizedText(ptBR: "O Finder não esvaziou a Lixeira (\(detail)). Você pode esvaziar pelo Dock.",
                                     en: "Finder didn't empty the Trash (\(detail)). You can empty it from the Dock.").localized
            case .failed(let detail):
                return LocalizedText(ptBR: "O Finder não moveu o app (\(detail)). Você pode arrastá-lo para a Lixeira.",
                                     en: "Finder didn't move the app (\(detail)). You can drag it to the Trash.").localized
            }
        }
    }

    /// Apps que pertencem ao sistema (App Store ou instalados por pacote) vão para a Lixeira pelo Finder.
    /// O próprio Finder pede a senha ao macOS (o DebloatCore nunca vê a senha) e o item pode voltar
    /// com "Pôr de volta". O evento é montado sem texto de script, então o caminho não é interpretado.
    public static func moveApplicationToTrashWithFinder(_ path: String) throws {
        let checked = try PathPolicy(home: NSHomeDirectory()).validateForRemoval(path)
        let parent = (checked as NSString).deletingLastPathComponent
        guard (checked as NSString).pathExtension.lowercased() == "app",
              parent == "/Applications" || parent == NSHomeDirectory() + "/Applications" else {
            throw FinderTrashError.notAnApp
        }
        try finderDelete([checked])
    }

    /// Pede ao Finder para mover caminhos já conferidos para a Lixeira, num pedido só
    /// (uma senha só), e espera a resposta.
    static func finderDelete(_ checked: [String]) throws {
        guard !checked.isEmpty else { return }
        let finder = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
        let event = NSAppleEventDescriptor(eventClass: fourCharCode("core"), eventID: fourCharCode("delo"),
                                           targetDescriptor: finder, returnID: -1 /* kAutoGenerateReturnID */,
                                           transactionID: 0 /* kAnyTransactionID */)
        let files = NSAppleEventDescriptor.list()
        for (index, path) in checked.enumerated() {
            files.insert(NSAppleEventDescriptor(fileURL: URL(fileURLWithPath: path)), at: index + 1)
        }
        event.setParam(files, forKeyword: fourCharCode("----"))
        try send(event)
        guard !checked.contains(where: { FileManager.default.fileExists(atPath: $0) }) else { throw FinderTrashError.cancelled }
    }

    /// Esvazia a Lixeira pelo Finder (evento "empty" do dicionário dele). Bloqueia até a resposta: chame fora da main.
    public static func emptyTrashWithFinder() throws {
        let finder = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
        do {
            try send(NSAppleEventDescriptor(eventClass: fourCharCode("fndr"), eventID: fourCharCode("empt"),
                                            targetDescriptor: finder, returnID: -1, transactionID: 0))
        } catch FinderTrashError.failed(let code) {
            throw FinderTrashError.trashNotEmptied(code)
        }
    }

    /// Envia e espera. O tempo é longo porque o Finder pode estar esperando a pessoa digitar a senha.
    private static func send(_ event: NSAppleEventDescriptor) throws {
        let code: Int
        do {
            let reply = try event.sendEvent(options: [.waitForReply, .canInteract], timeout: 300)
            // Alguns erros do Finder voltam dentro da resposta, sem lançar.
            code = Int(reply.paramDescriptor(forKeyword: fourCharCode("errn"))?.int32Value ?? 0)
        } catch {
            code = (error as NSError).code
        }
        switch code {
        case 0: return
        case -128: throw FinderTrashError.cancelled
        case -1743, -1744: throw FinderTrashError.automationDenied
        default: throw FinderTrashError.failed("\(code)")
        }
    }

    private static func fourCharCode(_ text: String) -> FourCharCode {
        text.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }

    /// Pede ao app para sair e espera até `timeout`. Não força o encerramento.
    public static func quit(bundleID: String, timeout: TimeInterval = 15) async -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        apps.forEach { $0.terminate() }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).allSatisfy(\.isTerminated) { return true }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        return false
    }
}

/// Processos que precisam reiniciar para um ajuste de preferência aparecer.
public enum SettingsRelauncher {
    static let byDomain: [String: String] = [
        "com.apple.dock": "Dock",
        "com.apple.WindowManager": "Dock",
        "com.apple.finder": "Finder",
        "com.apple.screencapture": "SystemUIServer",
    ]

    public static func processes(for operations: [SystemOperation]) -> Set<String> {
        Set(operations.compactMap { op in
            if case .setPreference(let t, _) = op { return byDomain[t.domain] }
            return nil
        })
    }

    /// Equivale a `killall`: o macOS abre o processo de novo na hora. Só processos da conta do usuário.
    public static func relaunch(_ names: Set<String>) {
        let uid = getuid()
        for pid in ProcessProbe.allPIDs() {
            guard let path = ProcessProbe.executablePath(pid: pid),
                  names.contains((path as NSString).lastPathComponent),
                  path.hasPrefix("/System/Library/CoreServices/") else { continue }
            var info = proc_bsdinfo()
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0,
                  info.pbi_uid == uid else { continue }
            kill(pid, SIGTERM)
        }
    }
}
