import Darwin
import Foundation

public struct CPULoad: Sendable, Codable {
    /// Uso por núcleo lógico, 0...1.
    public var perCore: [Double]
    public var total: Double
    public var loadAverage: [Double]
}

/// Uso de CPU por núcleo via `host_processor_info` (diferença entre duas leituras).
public final class CPUProbe: @unchecked Sendable {
    private var previous: [UInt32] = []
    private let lock = NSLock()

    public init() {}

    public func sample() -> CPULoad? {
        lock.lock(); defer { lock.unlock() }
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(MemoryProbe.host, PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            _ = vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                              vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let states = Int(CPU_STATE_MAX)
        let slots = Int(cpuCount) * states
        guard cpuCount > 0, slots <= infoCount else { return nil }
        var current = [UInt32](repeating: 0, count: slots)
        for i in 0..<current.count { current[i] = UInt32(bitPattern: info[i]) }

        defer { previous = current }
        guard previous.count == current.count else { return nil }
        var perCore: [Double] = []
        var busyAll = 0.0, totalAll = 0.0
        for c in 0..<Int(cpuCount) {
            func delta(_ s: Int32) -> Double {
                let i = c * states + Int(s)
                return Double(current[i] &- previous[i])
            }
            let user = delta(CPU_STATE_USER), sys = delta(CPU_STATE_SYSTEM)
            let nice = delta(CPU_STATE_NICE), idle = delta(CPU_STATE_IDLE)
            let busy = user + sys + nice, total = busy + idle
            perCore.append(total > 0 ? busy / total : 0)
            busyAll += busy
            totalAll += total
        }
        var avg = [Double](repeating: 0, count: 3)
        let averageCount = getloadavg(&avg, 3)
        guard totalAll > 0 else { return nil }
        return CPULoad(perCore: perCore, total: busyAll / totalAll,
                       loadAverage: Array(avg.prefix(max(0, Int(averageCount)))))
    }
}
