import Foundation
import MacVeyraCore

public struct SystemInfo: Sendable, Codable {
    public var model: String
    public var chip: String
    public var isAppleSilicon: Bool
    public var physicalMemory: UInt64
    public var performanceCores: Int?
    public var efficiencyCores: Int?
    public var logicalCPUs: Int
    public var macOS: MacOSVersion
    public var build: String
    public var hostName: String
    public var uptime: TimeInterval
}

public enum SystemInfoProbe {
    public static func read() -> SystemInfo {
        let pi = ProcessInfo.processInfo
        let arm = Sysctl.int32("hw.optional.arm64") == 1
        // Em Apple Silicon, perflevel0 = desempenho e perflevel1 = eficiência.
        let p = Sysctl.int32("hw.perflevel0.physicalcpu").map(Int.init)
        let e = Sysctl.int32("hw.perflevel1.physicalcpu").map(Int.init)
        return SystemInfo(
            model: Sysctl.string("hw.model") ?? "Mac",
            chip: Sysctl.string("machdep.cpu.brand_string") ?? "",
            isAppleSilicon: arm,
            physicalMemory: pi.physicalMemory,
            performanceCores: arm ? p : nil,
            efficiencyCores: arm ? e : nil,
            logicalCPUs: pi.processorCount,
            macOS: .current,
            build: Sysctl.string("kern.osversion") ?? "",
            hostName: Host.current().localizedName ?? "",
            uptime: pi.systemUptime)
    }
}
