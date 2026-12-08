import AppKit
import CryptoKit
import Foundation
import MacVeyraCore

/// Arquivos grandes, duplicados e sobras de apps removidos (ideias do PureMac, MIT, e do Pearcleaner,
/// Apache + Commons Clause; implementação própria). Nada é selecionado ou apagado sozinho: arquivos pessoais
/// vão para a Lixeira e sobras de apps para a quarentena do DebloatCore, ambas recuperáveis.
public enum FileFinder {
    public struct File: Identifiable, Hashable, Sendable {
        public var id: String { path }
        public var path: String
        public var bytes: Int64
        public var modified: Date?
    }

    public struct DuplicateSet: Identifiable, Hashable, Sendable {
        public var id: String { hash }
        public var hash: String
        public var files: [File]
        /// Espaço que volta apagando todas as cópias menos uma.
        public var wasted: Int64 { files.dropFirst().reduce(0) { $0 + $1.bytes } }
    }

    public static func defaultFolders(home: String = NSHomeDirectory()) -> [String] {
        ["Downloads", "Desktop", "Documents", "Movies", "Music", "Pictures"].map { home + "/" + $0 }
    }

    /// Percorre as pastas sem entrar em pacotes (.app, .photoslibrary…) e sem seguir links.
    static func walk(_ folders: [String], minBytes: Int64, isCancelled: () -> Bool, _ body: (File) -> Void) {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .contentModificationDateKey]
        for folder in folders {
            guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: keys,
                                                         options: [.skipsPackageDescendants, .skipsHiddenFiles],
                                                         errorHandler: { _, _ in true }) else { continue }
            for case let url as URL in e {
                if isCancelled() { return }
                guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, v.isSymbolicLink != true,
                      let size = v.totalFileAllocatedSize, Int64(size) >= minBytes else { continue }
                body(File(path: url.path, bytes: Int64(size), modified: v.contentModificationDate))
            }
        }
    }

    public static func largeFiles(in folders: [String] = defaultFolders(), minBytes: Int64 = 500_000_000,
                                  limit: Int = 200, isCancelled: () -> Bool = { false }) -> [File] {
        var out: [File] = []
        walk(folders, minBytes: minBytes, isCancelled: isCancelled) { out.append($0) }
        return Array(out.sorted { $0.bytes > $1.bytes }.prefix(limit))
    }

    /// Agrupa por tamanho, depois confirma com SHA-256 do arquivo inteiro.
    public static func duplicates(in folders: [String] = defaultFolders(), minBytes: Int64 = 10_000_000,
                                  isCancelled: () -> Bool = { false }) -> [DuplicateSet] {
        var bySize: [Int64: [File]] = [:]
        walk(folders, minBytes: minBytes, isCancelled: isCancelled) { bySize[$0.bytes, default: []].append($0) }
        var sets: [DuplicateSet] = []
        for (_, files) in bySize where files.count > 1 {
            if isCancelled() { break }
            var byHash: [String: [File]] = [:]
            for f in files { if let h = sha256(f.path, isCancelled: isCancelled) { byHash[h, default: []].append(f) } }
            for (h, group) in byHash where group.count > 1 {
                // A mais antiga primeiro: é a sugerida para ficar.
                sets.append(DuplicateSet(hash: h, files: group.sorted { ($0.modified ?? .distantPast) < ($1.modified ?? .distantPast) }))
            }
        }
        return sets.sorted { $0.wasted > $1.wasted }
    }

    static func sha256(_ path: String, isCancelled: () -> Bool) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            if isCancelled() { return nil }
            guard let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Manda para a Lixeira (recuperável pelo Finder). Só arquivos da conta do usuário dentro da pasta pessoal.
    public static func moveToTrash(_ paths: [String], home: String = NSHomeDirectory()) -> (moved: Int64, failed: [String]) {
        var moved: Int64 = 0
        var failed: [String] = []
        for path in paths {
            let resolved = (path as NSString).resolvingSymlinksInPath
            var info = stat()
            guard resolved.hasPrefix(home + "/"), !resolved.hasPrefix(home + "/Library/"), lstat(resolved, &info) == 0,
                  info.st_uid == geteuid() else { failed.append(path); continue }
            do {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: resolved), resultingItemURL: nil)
                moved += Int64(info.st_blocks) * 512
            } catch {
                failed.append(path)
            }
        }
        return (moved, failed)
    }
}

/// Pastas e preferências deixadas por apps que não estão mais instalados.
public enum OrphanFinder {
    public struct Orphan: Identifiable, Hashable, Sendable {
        public var id: String { path }
        public var bundleID: String
        public var path: String
        public var bytes: Int64
    }

    static let locations = ["Application Support", "Caches", "Containers", "Preferences", "Saved Application State",
                            "HTTPStorages", "WebKit", "Logs"]

    /// Nome no formato de identificador (com.empresa.app), ignorando os da Apple.
    static func bundleID(fromItemName name: String) -> String? {
        var id = name
        for ext in [".plist", ".savedState", ".binarycookies"] where id.hasSuffix(ext) { id = String(id.dropLast(ext.count)) }
        let parts = id.split(separator: ".")
        guard parts.count >= 3, !parts.contains("apple"), !id.hasPrefix("group."), !id.hasPrefix("systemgroup."),
              !id.hasPrefix("org.swift."),
              OperationValidator.isValidLabel(id), parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        return id
    }

    /// `known` devolve se há um app com o identificador (instalado ou aberto).
    public static func scan(home: String = NSHomeDirectory(), known: (String) -> Bool = OrphanFinder.isKnown) -> [Orphan] {
        var out: [Orphan] = []
        for loc in locations {
            let dir = home + "/Library/" + loc
            for name in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] {
                guard let id = bundleID(fromItemName: name), !known(id) else { continue }
                let path = dir + "/" + name
                out.append(Orphan(bundleID: id, path: path, bytes: CacheCleaner.allocatedSize(path)))
            }
        }
        return out.sorted { ($0.bundleID, $0.path) < ($1.bundleID, $1.path) }
    }

    nonisolated(unsafe) private static var installedIDs: Set<String>?

    /// Um identificador é conhecido se um app com ele (ou com um prefixo dele, para auxiliares
    /// como com.empresa.app.helper) existe ou está aberto, ou se pertence ao próprio DebloatCore.
    public static func isKnown(_ id: String) -> Bool {
        if id.lowercased().hasPrefix(AppIdentity.bundleIdentifier.lowercased()) { return true }
        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil { return true }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let installed = installedIDs ?? {
            var ids = Set<String>()
            for dir in ["/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
                for app in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where app.hasSuffix(".app") {
                    if let b = Bundle(path: dir + "/" + app)?.bundleIdentifier { ids.insert(b) }
                }
            }
            installedIDs = ids
            return ids
        }()
        let all = running.union(installed)
        let lower = id.lowercased()
        return all.contains { known in
            let k = known.lowercased()
            return lower == k || lower.hasPrefix(k + ".") || k.hasPrefix(lower + ".")
        }
    }
}
