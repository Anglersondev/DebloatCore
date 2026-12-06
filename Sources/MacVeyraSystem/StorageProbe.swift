import Foundation

public struct VolumeInfo: Sendable, Codable, Identifiable {
    public var id: String { path }
    public var path: String
    public var name: String
    public var total: Int64
    public var available: Int64?
    /// Espaço disponível considerando o que o macOS pode liberar (caches purgáveis).
    public var availableForImportantUsage: Int64?
    public var isInternal: Bool
    public var isRoot: Bool
    public var fileSystem: String?
}

public enum StorageProbe {
    public static func volumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey, .volumeIsInternalKey,
                                      .volumeIsRootFileSystemKey, .volumeLocalizedFormatDescriptionKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: Set(keys)), let total = v.volumeTotalCapacity else { return nil }
            return VolumeInfo(path: url.path, name: v.volumeName ?? url.lastPathComponent, total: Int64(total),
                              available: v.volumeAvailableCapacity.map { Int64($0) },
                              availableForImportantUsage: v.volumeAvailableCapacityForImportantUsage,
                              isInternal: v.volumeIsInternal ?? false, isRoot: v.volumeIsRootFileSystem ?? false,
                              fileSystem: v.volumeLocalizedFormatDescription)
        }
    }

    /// Snapshots locais do APFS (somente leitura, via `tmutil`).
    public static func localSnapshots() -> [String]? {
        guard let out = try? ProcessRunner.run("/usr/bin/tmutil", ["listlocalsnapshots", "/"]), out.status == 0 else { return nil }
        return out.stdout.split(separator: "\n").map(String.init).filter { $0.contains("com.apple") }
    }
}
