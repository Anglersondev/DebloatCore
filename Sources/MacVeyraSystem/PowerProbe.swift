import Foundation
import IOKit
import IOKit.ps

public struct PowerStatus: Sendable, Codable {
    public var hasBattery: Bool?
    public var percentage: Int?
    public var isCharging: Bool?
    public var onACPower: Bool?
    public var cycleCount: Int?
    /// Capacidade máxima atual sobre a de projeto, quando o hardware informa.
    public var healthPercent: Int?
    public var condition: String?
    public var timeRemainingMinutes: Int?
    public var lowPowerMode: Bool
    public var thermalState: String
}

public enum PowerProbe {
    public static func read() -> PowerStatus {
        var status = PowerStatus(hasBattery: nil, percentage: nil, isCharging: nil, onACPower: nil,
                                 cycleCount: nil, healthPercent: nil, condition: nil, timeRemainingMinutes: nil,
                                 lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                                 thermalState: thermalName(ProcessInfo.processInfo.thermalState))
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            status.hasBattery = false
            for ps in list {
                guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                      d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
                status.hasBattery = true
                if let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 {
                    status.percentage = min(100, Swift.max(0, cur * 100 / max))
                }
                status.isCharging = d[kIOPSIsChargingKey] as? Bool
                if let source = d[kIOPSPowerSourceStateKey] as? String {
                    if source == kIOPSACPowerValue { status.onACPower = true }
                    if source == kIOPSBatteryPowerValue { status.onACPower = false }
                }
                if let t = d[kIOPSTimeToEmptyKey] as? Int, t > 0 { status.timeRemainingMinutes = t }
                status.condition = d[kIOPSBatteryHealthKey] as? String
            }
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { _ = IOObjectRelease(service) }
            status.hasBattery = true
            func prop(_ k: String) -> Int? {
                (IORegistryEntryCreateCFProperty(service, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue
            }
            status.cycleCount = prop("CycleCount")
            // Em Apple Silicon a capacidade real fica em AppleRawMaxCapacity; MaxCapacity é percentual.
            if let raw = prop("AppleRawMaxCapacity") ?? prop("NominalChargeCapacity"), let design = prop("DesignCapacity"), design > 0 {
                status.healthPercent = min(100, raw * 100 / design)
            }
        }
        return status
    }

    static func thermalName(_ s: ProcessInfo.ThermalState) -> String {
        switch s {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    /// Asserções de energia ativas (apps impedindo o repouso), via `pmset -g assertions`.
    public static func sleepPreventingAssertions() -> [String]? {
        guard let out = try? ProcessRunner.run("/usr/bin/pmset", ["-g", "assertions"]), out.status == 0 else { return nil }
        return out.stdout.split(separator: "\n").map(String.init).filter {
            $0.contains("PreventUserIdleSystemSleep") || $0.contains("PreventSystemSleep")
                || $0.contains("PreventUserIdleDisplaySleep")
        }.filter { $0.contains("pid ") }.map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
