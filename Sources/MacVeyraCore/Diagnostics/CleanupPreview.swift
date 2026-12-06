import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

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

/// A bounded, read-only walk. Directory descriptors prevent following a link
/// even if an entry is replaced while the scan is in progress.
public struct CleanupPreviewScanner: Sendable {
    private let cacheRoot: URL
    private let timeLimit: Duration
    private static let directoryFlags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
    private static let packageExtensions: Set<String> = [
        "app", "bundle", "framework", "plugin", "appex", "kext", "xpc", "pkg", "rtfd"
    ]

    public init(cacheRoot: URL, timeLimit: Duration = .seconds(5)) {
        self.cacheRoot = cacheRoot.standardizedFileURL
        self.timeLimit = timeLimit
    }

    public func folders() throws -> [URL] {
        let fd = try openDirectory(cacheRoot.path)
        var directories: [URL] = []
        var inspected = 0
        let deadline = ContinuousClock.now + timeLimit
        try readDirectory(fd) { parent, name in
            try Task.checkCancellation()
            guard inspected < 2_000, ContinuousClock.now < deadline else { return false }
            inspected += 1
            guard let name, !name.hasPrefix(".") else { return true }
            var info = stat()
            if fstatat(parent, name, &info, AT_SYMLINK_NOFOLLOW) == 0,
               info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR), !Self.isPackage(name) {
                directories.append(cacheRoot.appendingPathComponent(name, isDirectory: true))
            }
            return true
        }
        return directories.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    public func scan(directory: URL) throws -> CleanupPreview {
        let root = cacheRoot.path
        let policy = PathPolicy(home: root, allowedRoots: [root], protectedPaths: [])
        let path = try policy.validateForRemoval(directory.path)
        let fd = try openRelativeDirectory(String(path.dropFirst(root.count + 1)))
        let deadline = ContinuousClock.now + timeLimit
        let scanLimit = 20_000
        let resultLimit = 100
        var inspected = 0
        var hadReadError = false
        var reachedLimit = false
        var items: [CleanupPreview.Item] = []

        func ranksBefore(_ a: CleanupPreview.Item, _ b: CleanupPreview.Item) -> Bool {
            a.logicalBytes == b.logicalBytes ? a.relativePath < b.relativePath : a.logicalBytes > b.logicalBytes
        }

        func walk(_ descriptor: Int32, prefix: String, depth: Int) throws {
            try readDirectory(descriptor) { parent, name in
                try Task.checkCancellation()
                guard inspected < scanLimit, ContinuousClock.now < deadline else {
                    reachedLimit = true
                    return false
                }
                inspected += 1
                guard let name, !name.hasPrefix(".") else { return true }
                var info = stat()
                guard fstatat(parent, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
                    hadReadError = true
                    return true
                }
                let relative = prefix.isEmpty ? name : prefix + "/" + name
                switch info.st_mode & mode_t(S_IFMT) {
                case mode_t(S_IFDIR) where !Self.isPackage(name):
                    guard depth < 12 else { reachedLimit = true; return true }
                    let child = openat(parent, name, Self.directoryFlags)
                    if child >= 0 {
                        do { try walk(child, prefix: relative, depth: depth + 1) }
                        catch is CancellationError { throw CancellationError() }
                        catch { hadReadError = true }
                    } else {
                        hadReadError = true
                    }
                case mode_t(S_IFREG) where info.st_size > 0:
                    let item = CleanupPreview.Item(relativePath: relative, logicalBytes: Int64(info.st_size))
                    if let index = items.firstIndex(where: { ranksBefore(item, $0) }) {
                        items.insert(item, at: index)
                    } else if items.count < resultLimit {
                        items.append(item)
                    }
                    if items.count > resultLimit { items.removeLast() }
                default:
                    break
                }
                return inspected < scanLimit && ContinuousClock.now < deadline
            }
        }

        try walk(fd, prefix: "", depth: 0)
        return CleanupPreview(items: items, inspected: inspected, hadReadError: hadReadError,
                              reachedLimit: reachedLimit || inspected == scanLimit || ContinuousClock.now >= deadline)
    }

    private func openDirectory(_ path: String) throws -> Int32 {
        let fd = open(path, Self.directoryFlags)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return fd
    }

    private func openRelativeDirectory(_ path: String) throws -> Int32 {
        var fd = try openDirectory(cacheRoot.path)
        for part in path.split(separator: "/") {
            let next = openat(fd, String(part), Self.directoryFlags)
            let openError = errno
            close(fd)
            guard next >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: openError) ?? .EIO) }
            fd = next
        }
        return fd
    }

    /// Takes ownership of the descriptor, including on failure.
    private func readDirectory(_ fd: Int32, visit: (Int32, String?) throws -> Bool) throws {
        guard let directory = fdopendir(fd) else {
            let openError = errno
            close(fd)
            throw POSIXError(POSIXErrorCode(rawValue: openError) ?? .EIO)
        }
        defer { closedir(directory) }
        while true {
            errno = 0
            guard let entry = readdir(directory) else {
                if errno != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                return
            }
            let name = withUnsafeBytes(of: &entry.pointee.d_name) { buffer in
                String(bytes: buffer.prefix { $0 != 0 }, encoding: .utf8)
            }
            guard name != ".", name != ".." else { continue }
            if try !visit(fd, name) { return }
        }
    }

    private static func isPackage(_ filename: String) -> Bool {
        packageExtensions.contains((filename as NSString).pathExtension.lowercased())
    }
}
