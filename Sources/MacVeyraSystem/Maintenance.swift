import Foundation
import MacVeyraCore

/// Manutenção que roda na conta do usuário, sem senha (ideias do Mole, GPL; comandos públicos da Apple).
/// Nada aqui mexe em arquivos pessoais: só refaz caches que o macOS recria.
public enum Maintenance {
    public enum Task: String, CaseIterable, Identifiable, Sendable {
        case quickLook, launchServices, restartDockFinder, userFontCache
        public var id: String { rawValue }

        public var title: LocalizedText {
            switch self {
            case .quickLook: return LocalizedText(ptBR: "Refazer miniaturas e Visualização Rápida", en: "Rebuild thumbnails and Quick Look")
            case .launchServices: return LocalizedText(ptBR: "Consertar o menu \"Abrir com\"", en: "Fix the \"Open With\" menu")
            case .restartDockFinder: return LocalizedText(ptBR: "Reiniciar Dock e Finder", en: "Restart Dock and Finder")
            case .userFontCache: return LocalizedText(ptBR: "Limpar cache de fontes da sua conta", en: "Clear your account's font cache")
            }
        }

        public var detail: LocalizedText {
            switch self {
            case .quickLook: return LocalizedText(ptBR: "Útil quando miniaturas aparecem erradas ou a barra de espaço não mostra o arquivo.",
                                                  en: "Helps when thumbnails look wrong or Space doesn't preview a file.")
            case .launchServices: return LocalizedText(ptBR: "Remove apps repetidos ou que já foram apagados da lista \"Abrir com\". Leva alguns segundos.",
                                                       en: "Removes duplicate or deleted apps from \"Open With\". Takes a few seconds.")
            case .restartDockFinder: return LocalizedText(ptBR: "Resolve Dock travado ou ícones que não atualizam. As janelas do Finder reabrem.",
                                                          en: "Fixes a stuck Dock or icons that don't refresh. Finder windows reopen.")
            case .userFontCache: return LocalizedText(ptBR: "Para fontes com aparência estranha. Vale depois de sair e entrar na conta.",
                                                      en: "For fonts that look wrong. Takes effect after logging out and back in.")
            }
        }
    }

    static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    public static func run(_ task: Task) throws {
        func check(_ out: ProcessRunner.Output, _ name: String) throws {
            guard out.status == 0 else {
                throw BackendError.commandFailed("\(name): \(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        }
        switch task {
        case .quickLook:
            try check(try ProcessRunner.run("/usr/bin/qlmanage", ["-r", "cache"], timeout: 30), "qlmanage -r cache")
            try check(try ProcessRunner.run("/usr/bin/qlmanage", ["-r"], timeout: 30), "qlmanage -r")
        case .launchServices:
            try check(try ProcessRunner.run(lsregister, ["-r", "-domain", "local", "-domain", "system", "-domain", "user"], timeout: 300), "lsregister")
        case .restartDockFinder:
            SettingsRelauncher.relaunch(["Dock", "Finder"])
        case .userFontCache:
            try check(try ProcessRunner.run("/usr/bin/atsutil", ["databases", "-removeUser"], timeout: 30), "atsutil")
        }
    }

    /// Comandos que exigem senha de administrador: o DebloatCore só mostra para você rodar no Terminal.
    public static let dnsFlushCommand = "sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder"
}

/// Tamanho de cada item de uma pasta, para navegar pelo que ocupa espaço (ideia do `mo analyze` do Mole).
public enum DiskAnalyzer {
    public struct Entry: Identifiable, Hashable, Sendable {
        public var id: String { path }
        public var name: String
        public var path: String
        public var bytes: Int64
        public var isDirectory: Bool
        /// Pastas de nuvem (iCloud, Google Drive…): medir poderia demorar muito e não reflete o disco.
        public var isCloud: Bool = false
        /// O tempo acabou antes de medir a pasta toda: o tamanho real é maior.
        public var isPartial: Bool = false
    }

    /// Não são medidas: arquivos na nuvem e pastas que o macOS protege.
    public static func isSkipped(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        let cloud = [home + "/Library/CloudStorage", home + "/Library/Mobile Documents"]
        return cloud.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    public static func children(of folder: String, timeLimit: TimeInterval = 60,
                                isCancelled: @Sendable () -> Bool = { false }) -> [Entry] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder) else { return [] }
        let paths = names.map { (folder as NSString).appendingPathComponent($0) }
        var results = [Entry?](repeating: nil, count: paths.count)
        let deadline = Date().addingTimeInterval(timeLimit)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: paths.count) { i in
            guard !isCancelled() else { return }
            let path = paths[i]
            var info = stat()
            guard lstat(path, &info) == 0 else { return }
            let dir = info.st_mode & S_IFMT == S_IFDIR
            let entry: Entry
            if isSkipped(path) {
                entry = Entry(name: names[i], path: path, bytes: 0, isDirectory: dir, isCloud: true)
            } else {
                let size = CacheCleaner.measure(path, deadline: deadline)
                entry = Entry(name: names[i], path: path, bytes: size.bytes, isDirectory: dir, isPartial: !size.complete)
            }
            lock.lock(); results[i] = entry; lock.unlock()
        }
        return results.compactMap { $0 }.filter { $0.bytes > 0 || $0.isCloud || $0.isPartial }.sorted { $0.bytes > $1.bytes }
    }
}
