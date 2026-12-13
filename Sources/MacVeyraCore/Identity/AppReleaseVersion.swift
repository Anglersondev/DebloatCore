import Foundation

public struct AppReleaseVersion: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case updateAvailable, current, installedIsNewer, buildUnknown
    }

    public let version: MacOSVersion
    public let build: Int?

    /// Published tags can include `-build9` to announce a new installer for the same version.
    public init?(tag: String) {
        let parts = (tag.hasPrefix("v") ? String(tag.dropFirst()) : tag).components(separatedBy: "-build")
        guard let version = MacOSVersion(string: parts[0]), parts.count <= 2 else { return nil }
        if parts.count == 2 {
            guard let build = Int(parts[1]), build > 0 else { return nil }
            self.build = build
        } else {
            self.build = nil
        }
        self.version = version
    }

    public func status(comparedTo installed: Self) -> Status {
        if version > installed.version { return .updateAvailable }
        if version < installed.version { return .installedIsNewer }
        guard let build, let installedBuild = installed.build else { return .buildUnknown }
        if build > installedBuild { return .updateAvailable }
        if build < installedBuild { return .installedIsNewer }
        return .current
    }
}
