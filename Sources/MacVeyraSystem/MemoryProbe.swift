import Darwin
import Foundation

public enum MemoryPressureLevel: String, Sendable, Codable {
    case normal, warning, critical, unknown
}

/// Instantâneo da memória virtual, nas mesmas categorias do Monitor de Atividade.
/// Todos os valores em bytes.
public struct MemorySnapshot: Sendable, Codable {
    public var date: Date
    public var physical: UInt64
    public var free: UInt64
    public var active: UInt64
    public var inactive: UInt64
    public var speculative: UInt64
    public var wired: UInt64
    /// Páginas ocupadas pelo compressor (memória física usada para guardar dados comprimidos).
    public var compressed: UInt64
    /// Quantidade de dados que estão comprimidos (antes da compressão).
    public var compressedOriginal: UInt64
    public var purgeable: UInt64
    /// Páginas mapeadas de arquivos (cache de arquivos, recuperável).
    public var fileBacked: UInt64
    /// Páginas anônimas (memória de apps).
    public var anonymous: UInt64
    public var swapTotal: UInt64
    public var swapUsed: UInt64
    public var pageins: UInt64
    public var pageouts: UInt64
    public var swapins: UInt64
    public var swapouts: UInt64
    public var compressions: UInt64
    public var decompressions: UInt64
    public var pressure: MemoryPressureLevel

    /// "Memória de apps": anônima menos o que é descartável.
    public var appMemory: UInt64 { anonymous > purgeable ? anonymous - purgeable : 0 }
    /// Usada = apps + wired + comprimida (fórmula do Monitor de Atividade).
    public var used: UInt64 { appMemory + wired + compressed }
    /// Recuperável sem pressão: cache de arquivos + descartável + livre.
    public var reclaimable: UInt64 { fileBacked + purgeable + free }
    public var compressionRatio: Double? {
        compressed > 0 ? Double(compressedOriginal) / Double(compressed) : nil
    }
}

public enum MemoryProbe {
    static let host = mach_host_self()

    public static func pageSize() -> UInt64 {
        UInt64(Sysctl.int64("hw.pagesize") ?? 16384)
    }

    public static func snapshot() -> MemorySnapshot? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        let ps = pageSize()
        let swap = Sysctl.value("vm.swapusage", as: xsw_usage.self)
        return MemorySnapshot(
            date: Date(),
            physical: ProcessInfo.processInfo.physicalMemory,
            free: UInt64(stats.free_count) * ps,
            active: UInt64(stats.active_count) * ps,
            inactive: UInt64(stats.inactive_count) * ps,
            speculative: UInt64(stats.speculative_count) * ps,
            wired: UInt64(stats.wire_count) * ps,
            compressed: UInt64(stats.compressor_page_count) * ps,
            compressedOriginal: UInt64(stats.total_uncompressed_pages_in_compressor) * ps,
            purgeable: UInt64(stats.purgeable_count) * ps,
            fileBacked: UInt64(stats.external_page_count) * ps,
            anonymous: UInt64(stats.internal_page_count) * ps,
            swapTotal: swap.map { UInt64($0.xsu_total) } ?? 0,
            swapUsed: swap.map { UInt64($0.xsu_used) } ?? 0,
            pageins: UInt64(stats.pageins),
            pageouts: UInt64(stats.pageouts),
            swapins: UInt64(stats.swapins),
            swapouts: UInt64(stats.swapouts),
            compressions: UInt64(stats.compressions),
            decompressions: UInt64(stats.decompressions),
            pressure: pressureLevel())
    }

    /// Nível de pressão do kernel (`kern.memorystatus_vm_pressure_level`: 1, 2 ou 4).
    public static func pressureLevel() -> MemoryPressureLevel {
        switch Sysctl.int32("kern.memorystatus_vm_pressure_level") {
        case 1: return .normal
        case 2: return .warning
        case 4: return .critical
        default: return .unknown
        }
    }
}

/// Eventos de pressão de memória do sistema, sem polling (seção 8).
public final class MemoryPressureMonitor: @unchecked Sendable {
    private var source: DispatchSourceMemoryPressure?
    private let queue = DispatchQueue(label: "macveyra.memory-pressure", qos: .utility)

    public init() {}

    public func start(_ handler: @escaping @Sendable (MemoryPressureLevel) -> Void) {
        stop()
        let s = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: queue)
        s.setEventHandler { [weak s] in
            guard let event = s?.data else { return }
            if event.contains(.critical) { handler(.critical) }
            else if event.contains(.warning) { handler(.warning) }
            else { handler(.normal) }
        }
        s.resume()
        source = s
    }

    public func stop() {
        source?.cancel()
        source = nil
    }

    deinit { stop() }
}

/// Histórico limitado de amostras e taxa de crescimento do swap.
public struct MemoryHistory: Sendable {
    public private(set) var samples: [MemorySnapshot] = []
    public let capacity: Int

    public init(capacity: Int = 360) { self.capacity = capacity }

    public mutating func append(_ s: MemorySnapshot) {
        samples.append(s)
        if samples.count > capacity { samples.removeFirst(samples.count - capacity) }
    }

    /// Crescimento do swap em bytes por minuto na janela disponível.
    public var swapGrowthPerMinute: Double? {
        guard let a = samples.first, let b = samples.last, b.date > a.date else { return nil }
        let minutes = b.date.timeIntervalSince(a.date) / 60
        return minutes > 0 ? (Double(b.swapUsed) - Double(a.swapUsed)) / minutes : nil
    }

    /// Páginas enviadas ao swap por minuto (atividade de paginação real).
    public var swapoutsPerMinute: Double? {
        guard let a = samples.first, let b = samples.last, b.date > a.date else { return nil }
        let minutes = b.date.timeIntervalSince(a.date) / 60
        return minutes > 0 ? Double(b.swapouts &- a.swapouts) / minutes : nil
    }
}
