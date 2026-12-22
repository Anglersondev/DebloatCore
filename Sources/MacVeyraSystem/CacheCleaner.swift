import AppKit
import Foundation
import MacVeyraCore

/// Limpeza real de arquivos temporários que os apps recriam sozinhos (seção 17).
/// Apaga só o conteúdo de pastas conhecidas da conta do usuário, nunca documentos,
/// históricos, cookies ou sessões. Cada item passa pela `PathPolicy` antes de ser apagado,
/// links simbólicos são removidos sem seguir o destino e caches de apps abertos são pulados.
public enum CacheCleaner {
    public enum Category: String, CaseIterable, Sendable, Identifiable {
        case appCaches, oldLogs, xcodeDerivedData, simulatorCaches, npmCache, pipCache, devToolCaches,
             deviceSupport, iosUpdates, macOSInstallers, removedApps
        public var id: String { rawValue }

        public var title: LocalizedText {
            switch self {
            case .appCaches: return LocalizedText(ptBR: "Cache dos apps", en: "App caches")
            case .oldLogs: return LocalizedText(ptBR: "Registros antigos (mais de 7 dias)", en: "Old logs (over 7 days)")
            case .xcodeDerivedData: return LocalizedText(ptBR: "Compilações do Xcode (DerivedData)", en: "Xcode builds (DerivedData)")
            case .simulatorCaches: return LocalizedText(ptBR: "Cache dos simuladores", en: "Simulator caches")
            case .npmCache: return LocalizedText(ptBR: "Cache do npm", en: "npm cache")
            case .pipCache: return LocalizedText(ptBR: "Cache do pip", en: "pip cache")
            case .devToolCaches: return LocalizedText(ptBR: "Outros caches de desenvolvimento", en: "Other developer caches")
            case .deviceSupport: return LocalizedText(ptBR: "Suporte a aparelhos do Xcode", en: "Xcode device support")
            case .iosUpdates: return LocalizedText(ptBR: "Atualizações baixadas de iPhone e iPad", en: "Downloaded iPhone and iPad updates")
            case .macOSInstallers: return LocalizedText(ptBR: "Instaladores do macOS", en: "macOS installers")
            case .removedApps: return LocalizedText(ptBR: "Apps removidos pelo DebloatCore", en: "Apps removed by DebloatCore")
            }
        }

        public var detail: LocalizedText {
            switch self {
            case .appCaches:
                return LocalizedText(ptBR: "Arquivos temporários que os apps recriam quando precisam. Apps abertos, serviços da Apple e pastas com sockets ficam de fora.",
                                     en: "Temporary files apps recreate when needed. Open apps, Apple services, and folders with sockets are skipped.")
            case .oldLogs:
                return LocalizedText(ptBR: "Registros de apps que não foram alterados na última semana.",
                                     en: "App logs not modified in the last week.")
            case .xcodeDerivedData:
                return LocalizedText(ptBR: "O Xcode refaz na próxima compilação, que fica mais demorada uma vez.",
                                     en: "Xcode rebuilds it on the next build, which takes longer once.")
            case .simulatorCaches:
                return LocalizedText(ptBR: "Recriado quando um simulador abre.", en: "Recreated when a simulator opens.")
            case .npmCache:
                return LocalizedText(ptBR: "Pacotes baixados de novo quando um projeto precisar.", en: "Packages download again when a project needs them.")
            case .pipCache:
                return LocalizedText(ptBR: "Pacotes Python baixados de novo quando necessário.", en: "Python packages download again when needed.")
            case .devToolCaches:
                return LocalizedText(ptBR: "pnpm, Bun, uv, Poetry, Gradle, Cargo e Go. Baixados de novo quando um projeto precisar.",
                                     en: "pnpm, Bun, uv, Poetry, Gradle, Cargo and Go. Downloaded again when a project needs them.")
            case .deviceSupport:
                return LocalizedText(ptBR: "Arquivos que o Xcode copia de cada iPhone/iPad conectado. Voltam ao conectar de novo.",
                                     en: "Files Xcode copies from each connected iPhone/iPad. They come back when you connect again.")
            case .iosUpdates:
                return LocalizedText(ptBR: "Arquivos .ipsw já usados para atualizar aparelhos. Backups nunca entram aqui.",
                                     en: ".ipsw files already used to update devices. Backups are never included.")
            case .macOSInstallers:
                return LocalizedText(ptBR: "Apps \"Instalar macOS\" que sobram depois de atualizar. Vão para a Lixeira.",
                                     en: "\"Install macOS\" apps left after updating. They go to the Trash.")
            case .removedApps:
                return LocalizedText(ptBR: "Apps que você desinstalou pelo DebloatCore e ainda dava para recuperar. Vão para a Lixeira.",
                                     en: "Apps you uninstalled with DebloatCore that could still be restored. They go to the Trash.")
            }
        }

        /// Selecionadas por padrão: só o que é recriado sem perda.
        public var selectedByDefault: Bool { self != .removedApps && self != .macOSInstallers }

        /// Vão para a Lixeira em vez de serem apagados.
        var movesToTrash: Bool { self == .removedApps || self == .macOSInstallers }

        var isCache: Bool {
            switch self {
            case .appCaches, .xcodeDerivedData, .simulatorCaches, .npmCache, .pipCache, .devToolCaches: return true
            default: return false
            }
        }

        func roots(home: String) -> [String] {
            switch self {
            case .devToolCaches:
                return [home + "/Library/pnpm/store", home + "/.bun/install/cache", home + "/.cache/uv",
                        home + "/Library/Caches/pypoetry", home + "/.gradle/caches", home + "/.cargo/registry/cache",
                        home + "/go/pkg/mod/cache/download"]
            case .deviceSupport:
                return ["iOS", "watchOS", "tvOS", "visionOS"].map { home + "/Library/Developer/Xcode/\($0) DeviceSupport" }
            case .iosUpdates:
                return ["iPhone", "iPad", "iPod"].map { home + "/Library/iTunes/\($0) Software Updates" }
            case .macOSInstallers:
                return ["/Applications"]
            default:
                return [root(home: home)]
            }
        }

        func root(home: String) -> String {
            switch self {
            case .devToolCaches, .deviceSupport, .iosUpdates, .macOSInstallers: return roots(home: home)[0]
            case .appCaches: return home + "/Library/Caches"
            case .oldLogs: return home + "/Library/Logs"
            case .xcodeDerivedData: return home + "/Library/Developer/Xcode/DerivedData"
            case .simulatorCaches: return home + "/Library/Developer/CoreSimulator/Caches"
            case .npmCache: return home + "/.npm/_cacache"
            case .pipCache: return home + "/Library/Caches/pip"
            case .removedApps: return home + "/Library/Application Support/\(AppIdentity.supportDirectoryName)/Quarantine"
            }
        }
    }

    public struct Item: Sendable, Hashable {
        public var path: String
        public var bytes: Int64
    }

    public struct Group: Sendable, Identifiable {
        public var category: Category
        public var items: [Item]
        public var id: String { category.id }
        public var bytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
    }

    public struct Result: Sendable {
        public var removedBytes: Int64
        public var removedItems: Int
        public var skipped: [String]
    }

    /// Pastas de cache que nunca são apagadas (dados que não se recriam sozinhos ou já estão em outra categoria).
    static let keptCacheFolders: Set<String> = [
        "pip", "pypoetry", "cloudkit", "familycircle", "sirientitycache",
        // O mise guarda aqui o estado das ferramentas instaladas, não só downloads.
        "mise",
    ]

    private static func isProtectedAppCache(_ name: String, openApps: Set<OpenApp>) -> Bool {
        let lower = name.lowercased()
        return lower.hasPrefix("com.apple.") || keptCacheFolders.contains(lower)
            || CacheOwnership.isInUse(folder: name, by: openApps)
    }

    public static func scan(home: String = NSHomeDirectory(), openApps: Set<OpenApp> = openApps(),
                            isCancelled: () -> Bool = { false }) -> [Group] {
        let fm = FileManager.default
        let weekAgo = Date().addingTimeInterval(-7 * 86_400)
        var groups: [Group] = []
        for category in Category.allCases {
            if isCancelled() { break }
            var items: [Item] = []
            for root in category.roots(home: home) {
            guard let names = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for name in names where name != ".DS_Store" {
                if isCancelled() { break }
                let path = root + "/" + name
                switch category {
                case .appCaches:
                    // Serviços da Apple rodam em segundo plano sem aparecer como app aberto.
                    if isProtectedAppCache(name, openApps: openApps) { continue }
                case .oldLogs:
                    // A data da pasta não diz a idade dos registros dentro dela. Pasta inteira só
                    // quando todos os arquivos são antigos; senão, só os arquivos antigos.
                    items.append(contentsOf: oldLogItems(path, olderThan: weekAgo))
                    continue
                case .removedApps:
                    guard UUID(uuidString: name) != nil else { continue }
                case .macOSInstallers:
                    guard isMacOSInstaller(path) else { continue }
                case .iosUpdates:
                    guard name.hasSuffix(".ipsw") else { continue }
                default: break
                }
                let size: Int64
                if category.isCache {
                    guard let cacheSize = removableCacheSize(path, isCancelled: isCancelled) else { continue }
                    size = cacheSize
                } else {
                    size = allocatedSize(path)
                }
                if size > 0 { items.append(Item(path: path, bytes: size)) }
            }
            }
            if !items.isEmpty {
                groups.append(Group(category: category, items: items.sorted { $0.bytes > $1.bytes }))
            }
        }
        return groups
    }

    /// Itens antigos de um registro: o próprio caminho se tudo nele tem mais de 7 dias,
    /// ou só os arquivos antigos de dentro quando a pasta mistura registros novos e antigos.
    static func oldLogItems(_ path: String, olderThan limit: Date) -> [Item] {
        var info = stat()
        guard lstat(path, &info) == 0 else { return [] }
        let modified = Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec))
        guard info.st_mode & S_IFMT == S_IFDIR else {
            let size = Int64(info.st_blocks) * 512
            return modified < limit && size > 0 ? [Item(path: path, bytes: size)] : []
        }
        let keys: [URLResourceKey] = [.contentModificationDateKey, .totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: path), includingPropertiesForKeys: keys,
                                                     options: [], errorHandler: { _, _ in true }) else { return [] }
        var old: [Item] = []
        var hasRecent = false
        for case let url as URL in e {
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            if let date = v.contentModificationDate, date < limit {
                let size = Int64(v.totalFileAllocatedSize ?? 0)
                if size > 0 { old.append(Item(path: url.path, bytes: size)) }
            } else {
                hasRecent = true
            }
        }
        if hasRecent { return old }
        let total = old.reduce(0) { $0 + $1.bytes }
        return total > 0 ? [Item(path: path, bytes: total)] : []
    }

    /// Só apps "Instalar macOS" da Apple, conferidos pelo identificador do pacote.
    static func isMacOSInstaller(_ path: String) -> Bool {
        let name = (path as NSString).lastPathComponent
        guard name.hasPrefix("Install macOS"), name.hasSuffix(".app"),
              let id = Bundle(path: path)?.bundleIdentifier else { return false }
        return id.hasPrefix("com.apple.InstallAssistant")
    }

    public static func openApps() -> Set<OpenApp> {
        Set(NSWorkspace.shared.runningApplications.compactMap { app in
            app.bundleIdentifier.map { OpenApp(bundleID: $0, name: app.localizedName) }
        })
    }

    /// Apaga os itens. Apps removidos vão para a Lixeira em vez de serem apagados.
    public static func clean(_ groups: [Group], home: String = NSHomeDirectory()) -> Result {
        let fm = FileManager.default
        let policy = PathPolicy(home: home, allowedRoots: Category.allCases.filter { $0 != .macOSInstallers }.flatMap { $0.roots(home: home) })
        var result = Result(removedBytes: 0, removedItems: 0, skipped: [])
        for group in groups {
            for item in group.items {
                do {
                    if group.category == .macOSInstallers {
                        // Fora da pasta pessoal: só o instalador conferido, e para a Lixeira.
                        guard isMacOSInstaller(item.path), (item.path as NSString).deletingLastPathComponent == "/Applications" else {
                            throw CocoaError(.fileWriteNoPermission)
                        }
                        try fm.trashItem(at: URL(fileURLWithPath: item.path), resultingItemURL: nil)
                        result.removedBytes += item.bytes
                        result.removedItems += 1
                        continue
                    }
                    let path = try policy.validateForRemoval(item.path)
                    var info = stat()
                    guard lstat(path, &info) == 0 else { continue }
                    guard info.st_uid == geteuid() else { throw CocoaError(.fileWriteNoPermission) }
                    if group.category == .appCaches {
                        let name = URL(fileURLWithPath: path).lastPathComponent
                        guard !isProtectedAppCache(name, openApps: openApps()) else { throw CocoaError(.fileWriteNoPermission) }
                    }
                    var removedBytes = item.bytes
                    if group.category.isCache {
                        guard let currentSize = removableCacheSize(path) else { throw CocoaError(.fileWriteNoPermission) }
                        removedBytes = currentSize
                    }
                    if group.category.movesToTrash {
                        try fm.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
                    } else {
                        try fm.removeItem(atPath: path)
                    }
                    result.removedBytes += removedBytes
                    result.removedItems += 1
                } catch {
                    result.skipped.append(item.path)
                }
            }
        }
        return result
    }

    /// Refuse a cache when it contains an active endpoint, crosses a mount, or cannot be inspected.
    /// lstat treats symbolic links as entries and never follows their targets.
    private static func removableCacheSize(_ path: String, isCancelled: () -> Bool = { false }) -> Int64? {
        var root = stat()
        var parent = stat()
        let parentPath = (path as NSString).deletingLastPathComponent
        guard !isCancelled(), lstat(path, &root) == 0, stat(parentPath, &parent) == 0,
              root.st_dev == parent.st_dev else { return nil }
        switch root.st_mode & S_IFMT {
        case S_IFREG, S_IFLNK: return Int64(root.st_blocks) * 512
        case S_IFDIR: break
        default: return nil
        }

        var unreadable = false
        guard let entries = FileManager.default.enumerator(at: URL(fileURLWithPath: path),
                                                           includingPropertiesForKeys: [], options: [],
                                                           errorHandler: { _, _ in unreadable = true; return false }) else { return nil }
        var total: Int64 = 0
        var hardLinks = Set<ino_t>()
        for case let entry as URL in entries {
            var info = stat()
            guard !isCancelled(), lstat(entry.path, &info) == 0, info.st_dev == root.st_dev else { return nil }
            switch info.st_mode & S_IFMT {
            case S_IFREG:
                if info.st_nlink == 1 || hardLinks.insert(info.st_ino).inserted { total += Int64(info.st_blocks) * 512 }
            case S_IFDIR, S_IFLNK: break
            default: return nil
            }
        }
        return unreadable ? nil : total
    }

    /// Tamanho ocupado em disco, sem seguir links simbólicos.
    public static func allocatedSize(_ path: String) -> Int64 {
        measure(path, deadline: .distantFuture).bytes
    }

    /// Como `allocatedSize`, mas avisa quando o tempo acabou antes de percorrer a pasta toda.
    public static func measure(_ path: String, deadline: Date) -> (bytes: Int64, complete: Bool) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return (0, true) }
        if info.st_mode & S_IFMT != S_IFDIR { return (Int64(info.st_blocks) * 512, true) }
        var total: Int64 = 0
        guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: path),
                                                     includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isSymbolicLinkKey],
                                                     options: [], errorHandler: { _, _ in true }) else { return (0, true) }
        var count = 0
        for case let url as URL in e {
            count += 1
            if count % 2048 == 0, Date() > deadline { return (total, false) }
            let v = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isSymbolicLinkKey])
            if v?.isSymbolicLink == true { continue }
            total += Int64(v?.totalFileAllocatedSize ?? 0)
        }
        return (total, true)
    }
}
