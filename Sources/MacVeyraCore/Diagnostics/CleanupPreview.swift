import Foundation

/// Prévia de arquivos regulares em uma pasta de cache escolhida pelo usuário.
public struct CleanupPreview: Sendable {
    public struct Item: Sendable, Identifiable {
        public let relativePath: String
        public let logicalBytes: Int64
        public var id: String { relativePath }
    }

    public let items: [Item]
    public let inspected: Int
    public let hadReadError: Bool
    public let reachedLimit: Bool
}

/// Inspeção limitada ao cache de usuário. Não segue links nem modifica arquivos.
public struct CleanupPreviewScanner: Sendable {
    private let cacheRoot: URL

    public init(cacheRoot: URL) { self.cacheRoot = cacheRoot.standardizedFileURL }

    public func scan(directory: URL) throws -> CleanupPreview {
        let root = cacheRoot.path
        let policy = PathPolicy(home: root, allowedRoots: [root], protectedPaths: [])
        let path = try policy.validateForRemoval(directory.path)
        let url = URL(fileURLWithPath: path, isDirectory: true)
        let scanRoot = url.standardizedFileURL.path
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let folder = try url.resourceValues(forKeys: keys)
        guard folder.isDirectory == true, folder.isSymbolicLink != true else {
            throw ValidationError.pathRejected(path, reason: "escolha uma pasta de cache que não seja um link")
        }

        var hadReadError = false
        guard let entries = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in hadReadError = true; return true })
        else { throw BackendError.notFound(path) }

        // Limita os itens examinados e os itens exibidos na prévia.
        let scanLimit = 20_000
        let resultLimit = 100
        var inspected = 0
        var items: [CleanupPreview.Item] = []
        for case let file as URL in entries {
            if inspected == scanLimit { break }
            try Task.checkCancellation()
            inspected += 1
            guard let info = try? file.resourceValues(forKeys: keys) else {
                hadReadError = true
                entries.skipDescendants()
                continue
            }
            if info.isSymbolicLink == true {
                entries.skipDescendants()
                continue
            }
            guard info.isRegularFile == true, let size = info.fileSize, size > 0 else { continue }
            // Foundation may enumerate a /var directory using its /private/var spelling.
            let filePath = file.standardizedFileURL.path
            guard PathPolicy.isAncestor(scanRoot, of: filePath) else { continue }
            let relative = String(filePath.dropFirst(scanRoot.count + 1))
            items.append(CleanupPreview.Item(relativePath: relative, logicalBytes: Int64(size)))
        }
        items.sort { a, b in
            a.logicalBytes == b.logicalBytes ? a.relativePath < b.relativePath : a.logicalBytes > b.logicalBytes
        }
        return CleanupPreview(items: Array(items.prefix(resultLimit)), inspected: inspected, hadReadError: hadReadError,
                              reachedLimit: inspected == scanLimit)
    }
}
