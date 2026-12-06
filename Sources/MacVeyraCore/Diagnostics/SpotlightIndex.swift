import Foundation

public struct SpotlightIndex: Equatable, Identifiable, Sendable {
    public enum State: String, Equatable, Sendable { case enabled, disabled, unknown }

    public let path: String
    public let state: State
    public var id: String { path }

    /// Interpreta o resultado inglês de `mdutil -as`, um bloco por volume.
    public static func parse(_ output: String) -> [SpotlightIndex] {
        var volumes: [String: State] = [:]
        var path: String?
        for line in output.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("/"), text.hasSuffix(":") {
                let volume = String(text.dropLast())
                path = volume
                volumes[volume] = .unknown
            } else if let path {
                switch text {
                case "Indexing enabled.": volumes[path] = .enabled
                case "Indexing disabled.": volumes[path] = .disabled
                default: break
                }
            }
        }
        return volumes.keys.sorted().map { SpotlightIndex(path: $0, state: volumes[$0] ?? .unknown) }
    }
}
