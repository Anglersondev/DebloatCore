import Foundation

public struct ProfileBackup: Identifiable, Sendable {
    public let id: UUID
    public let savedAt: Date
    public let profile: OptimizationProfile
}

/// Separate local snapshots. Each file uses the ordinary profile export format.
public struct ProfileBackupStore: Sendable {
    public struct Listing: Sendable {
        public let backups: [ProfileBackup]
        public let unreadableCount: Int
    }

    private let directory: URL
    private let validator: ProfileValidator

    public init(directory: URL, catalog: Catalog) {
        self.directory = directory
        self.validator = ProfileValidator(catalog: catalog)
    }

    public func save(_ profile: OptimizationProfile) throws {
        try validator.validate(profile)
        let data = try validator.export(profile)
        guard data.count <= ProfileValidator.maximumImportBytes else { throw ProfileError.tooLarge }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try validateDirectory()
        let file = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("json")
        try data.write(to: file, options: .atomic)
    }

    public func list() throws -> Listing {
        guard FileManager.default.fileExists(atPath: directory.path) else {
            return Listing(backups: [], unreadableCount: 0)
        }
        try validateDirectory()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys),
                                                                 options: [.skipsHiddenFiles])
        var backups: [ProfileBackup] = []
        var unreadableCount = 0
        for file in files where file.pathExtension == "json" {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let attributes = try? file.resourceValues(forKeys: keys),
                  attributes.isRegularFile == true, attributes.isSymbolicLink == false,
                  let savedAt = attributes.contentModificationDate,
                  let profile = try? validator.importProfile(from: file) else {
                unreadableCount += 1
                continue
            }
            backups.append(ProfileBackup(id: id, savedAt: savedAt, profile: profile))
        }
        backups.sort { ($0.savedAt, $0.id.uuidString) > ($1.savedAt, $1.id.uuidString) }
        return Listing(backups: backups, unreadableCount: unreadableCount)
    }

    private func validateDirectory() throws {
        let attributes = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard attributes.isDirectory == true, attributes.isSymbolicLink == false else {
            throw CocoaError(.fileReadInvalidFileName, userInfo: [NSURLErrorKey: directory])
        }
    }
}
