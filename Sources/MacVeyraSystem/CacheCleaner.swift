import AppKit
import Foundation
import MacVeyraCore

/// Limpeza real de arquivos temporários que os apps recriam sozinhos (seção 17).
/// Apaga só o conteúdo de pastas conhecidas da conta do usuário, nunca documentos,
/// históricos, cookies ou sessões. Cada item passa pela `PathPolicy` antes de ser apagado,
/// links simbólicos são removidos sem seguir o destino e caches de apps abertos são pulados.
public enum CacheCleaner {
    public enum Category: String, CaseIterable, Sendable, Identifiable {
        case appCaches, oldLogs, xcodeDerivedData, simulatorCaches, npmCache, pipCache, removedApps
        public var id: String { rawValue }

        public var title: LocalizedText {
            switch self {
            case .appCaches: return LocalizedText(ptBR: "Cache dos apps", en: "App caches")
            case .oldLogs: return LocalizedText(ptBR: "Registros antigos (mais de 7 dias)", en: "Old logs (over 7 days)")
            case .xcodeDerivedData: return LocalizedText(ptBR: "Compilações do Xcode (DerivedData)", en: "Xcode builds (DerivedData)")
            case .simulatorCaches: return LocalizedText(ptBR: "Cache dos simuladores", en: "Simulator caches")
            case .npmCache: return LocalizedText(ptBR: "Cache do npm", en: "npm cache")
            case .pipCache: return LocalizedText(ptBR: "Cache do pip", en: "pip cache")
            case .removedApps: return LocalizedText(ptBR: "Apps removidos pelo DebloatCore", en: "Apps removed by DebloatCore")
            }
        }

        public var detail: LocalizedText {
            switch self {
            case .appCaches:
                return LocalizedText(ptBR: "Arquivos temporários que os apps recriam quando precisam. Os apps abertos agora são pulados.",
                                     en: "Temporary files apps recreate when needed. Apps open right now are skipped.")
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
            case .removedApps:
                return LocalizedText(ptBR: "Apps que você desinstalou pelo DebloatCore e ainda dava para recuperar. Vão para a Lixeira.",
                                     en: "Apps you uninstalled with DebloatCore that could still be restored. They go to the Trash.")
            }
        }

        /// Selecionadas por padrão: só o que é recriado sem perda.
        public var selectedByDefault: Bool { self != .removedApps }

        func root(home: String) -> String {
            switch self {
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
        "pip", "com.apple.HomeKit", "com.apple.containermanagerd", "CloudKit", "com.apple.bird",
        "FamilyCircle", "com.apple.ap.adprivacyd", "com.apple.nsurlsessiond",
    ]

    public static func scan(home: String = NSHomeDirectory(), runningBundleIDs: Set<String> = runningBundleIDs(),
                            isCancelled: () -> Bool = { false }) -> [Group] {
        let fm = FileManager.default
        let weekAgo = Date().addingTimeInterval(-7 * 86_400)
        var groups: [Group] = []
        for category in Category.allCases {
            if isCancelled() { break }
            let root = category.root(home: home)
            guard let names = try? fm.contentsOfDirectory(atPath: root) else { continue }
            var items: [Item] = []
            for name in names where name != ".DS_Store" {
                if isCancelled() { break }
                let path = root + "/" + name
                switch category {
                case .appCaches:
                    if keptCacheFolders.contains(name) || runningBundleIDs.contains(name) { continue }
                case .oldLogs:
                    guard let attrs = try? fm.attributesOfItem(atPath: path), let date = attrs[.modificationDate] as? Date,
                          date < weekAgo else { continue }
                case .removedApps:
                    guard UUID(uuidString: name) != nil else { continue }
                default: break
                }
                let size = allocatedSize(path)
                if size > 0 { items.append(Item(path: path, bytes: size)) }
            }
            if !items.isEmpty {
                groups.append(Group(category: category, items: items.sorted { $0.bytes > $1.bytes }))
            }
        }
        return groups
    }

    public static func runningBundleIDs() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    /// Apaga os itens. Apps removidos vão para a Lixeira em vez de serem apagados.
    public static func clean(_ groups: [Group], home: String = NSHomeDirectory()) -> Result {
        let fm = FileManager.default
        let policy = PathPolicy(home: home, allowedRoots: Category.allCases.map { $0.root(home: home) })
        var result = Result(removedBytes: 0, removedItems: 0, skipped: [])
        for group in groups {
            for item in group.items {
                do {
                    let path = try policy.validateForRemoval(item.path)
                    var info = stat()
                    guard lstat(path, &info) == 0 else { continue }
                    guard info.st_uid == geteuid() else { throw CocoaError(.fileWriteNoPermission) }
                    if group.category == .removedApps {
                        try fm.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
                    } else {
                        try fm.removeItem(atPath: path)
                    }
                    result.removedBytes += item.bytes
                    result.removedItems += 1
                } catch {
                    result.skipped.append(item.path)
                }
            }
        }
        return result
    }

    /// Tamanho ocupado em disco, sem seguir links simbólicos.
    public static func allocatedSize(_ path: String) -> Int64 {
        var info = stat()
        guard lstat(path, &info) == 0 else { return 0 }
        if info.st_mode & S_IFMT != S_IFDIR { return Int64(info.st_blocks) * 512 }
        var total: Int64 = 0
        guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: path),
                                                     includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isSymbolicLinkKey],
                                                     options: [], errorHandler: { _, _ in true }) else { return 0 }
        for case let url as URL in e {
            let v = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isSymbolicLinkKey])
            if v?.isSymbolicLink == true { continue }
            total += Int64(v?.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
