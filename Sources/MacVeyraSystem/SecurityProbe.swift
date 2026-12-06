import Foundation

public enum ProtectionState: String, Sendable, Codable {
    case enabled, disabled, unknown
}

public struct SecurityStatus: Sendable, Codable {
    public var sip: ProtectionState
    public var fileVault: ProtectionState
    public var gatekeeper: ProtectionState
}

/// Leitura do estado das proteções (seção 22). Nunca altera nada.
public enum SecurityProbe {
    public static func read() -> SecurityStatus {
        SecurityStatus(sip: sip(), fileVault: fileVault(), gatekeeper: gatekeeper())
    }

    public static func sip() -> ProtectionState {
        guard let o = try? ProcessRunner.run("/usr/bin/csrutil", ["status"]), o.status == 0 else { return .unknown }
        return parseSIP(o.stdout)
    }

    public static func parseSIP(_ s: String) -> ProtectionState {
        let l = s.lowercased()
        if l.contains("status: enabled") { return .enabled }
        if l.contains("status: disabled") { return .disabled }
        return .unknown
    }

    public static func fileVault() -> ProtectionState {
        guard let o = try? ProcessRunner.run("/usr/bin/fdesetup", ["status"]), o.status == 0 else { return .unknown }
        if o.stdout.contains("FileVault is On") { return .enabled }
        if o.stdout.contains("FileVault is Off") { return .disabled }
        return .unknown
    }

    public static func gatekeeper() -> ProtectionState {
        guard let o = try? ProcessRunner.run("/usr/sbin/spctl", ["--status"]), o.status == 0 else { return .unknown }
        let all = o.stdout + o.stderr
        if all.contains("assessments enabled") { return .enabled }
        if all.contains("assessments disabled") { return .disabled }
        return .unknown
    }
}
