import Foundation

public struct MacOSVersion: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var major: Int
    public var minor: Int
    public var patch: Int

    public init(_ major: Int, _ minor: Int = 0, _ patch: Int = 0) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    /// Aceita "15", "15.1" ou "15.1.2".
    public init?(string: String) {
        let components = string.split(separator: ".", omittingEmptySubsequences: false)
        let parts = components.compactMap { Int($0) }
        guard (1...3).contains(components.count), parts.count == components.count,
              parts.allSatisfy({ $0 >= 0 }) else { return nil }
        self.init(parts[0], parts.count > 1 ? parts[1] : 0, parts.count > 2 ? parts[2] : 0)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let v = MacOSVersion(string: s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "versão inválida: \(s)")
        }
        self = v
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }

    public static var current: MacOSVersion {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return MacOSVersion(v.majorVersion, v.minorVersion, v.patchVersion)
    }

    public static func < (a: MacOSVersion, b: MacOSVersion) -> Bool {
        (a.major, a.minor, a.patch) < (b.major, b.minor, b.patch)
    }

    public var description: String { patch == 0 ? "\(major).\(minor)" : "\(major).\(minor).\(patch)" }
}
