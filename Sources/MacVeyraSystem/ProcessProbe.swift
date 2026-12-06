import Darwin
import Foundation

/// Informações de um processo obtidas por libproc. Campos opcionais ficam `nil`
/// quando o macOS não permite a leitura (processos de outros usuários ou protegidos).
public struct ProcessSample: Sendable, Codable, Identifiable, Hashable {
    public var id: Int32 { pid }
    public var pid: Int32
    public var ppid: Int32
    public var uid: UInt32
    public var name: String
    public var path: String?
    /// Memória residente (inclui páginas compartilhadas).
    public var residentBytes: UInt64?
    /// Footprint físico (o que o Monitor de Atividade chama de "Memória").
    public var footprintBytes: UInt64?
    /// Tempo total de CPU em unidades de `mach_absolute_time` (convertido por `CPUUsageTracker`).
    public var cpuTimeNanos: UInt64?
    public var threads: Int32?
    /// Despertares do processador (idle wakeups), indicador de consumo em repouso.
    public var idleWakeups: UInt64?
    public var startTime: Date?

    /// Bundle `.app` mais externo que contém o executável, se houver.
    public var appBundlePath: String? {
        guard let path else { return nil }
        guard let r = path.range(of: ".app/") else { return path.hasSuffix(".app") ? path : nil }
        return String(path[..<r.lowerBound]) + ".app"
    }

    public var appName: String {
        if let b = appBundlePath { return ((b as NSString).lastPathComponent as NSString).deletingPathExtension }
        return name
    }
}

public enum ProcessProbe {
    static let pathBufferSize = 4 * 1024 * 4 // PROC_PIDPATHINFO_MAXSIZE

    public static func allPIDs() -> [Int32] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(estimate) + 64)
        let n = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard n > 0 else { return [] }
        return Array(pids.prefix(Int(n))).filter { $0 > 0 }
    }

    public static func sample(pid: Int32) -> ProcessSample? {
        var bsd = proc_bsdinfo()
        let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, bsdSize) == bsdSize else { return nil }

        let name: String = withUnsafePointer(to: &bsd.pbi_name) { p in
            p.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) * 2) { String(cString: $0) }
        }
        var pathBuf = [CChar](repeating: 0, count: pathBufferSize)
        let pathLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
        let path = pathLen > 0 ? String(cString: pathBuf) : nil

        var task = proc_taskinfo()
        let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
        let hasTask = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, taskSize) == taskSize

        var usage = rusage_info_v4()
        let hasUsage = withUnsafeMutablePointer(to: &usage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        } == 0

        let start = Date(timeIntervalSince1970: TimeInterval(bsd.pbi_start_tvsec) + TimeInterval(bsd.pbi_start_tvusec) / 1_000_000)
        return ProcessSample(
            pid: pid,
            ppid: Int32(bsd.pbi_ppid),
            uid: bsd.pbi_uid,
            name: name.isEmpty ? (path.map { ($0 as NSString).lastPathComponent } ?? "?") : name,
            path: path,
            residentBytes: hasTask ? task.pti_resident_size : nil,
            footprintBytes: hasUsage ? usage.ri_phys_footprint : nil,
            cpuTimeNanos: hasTask ? task.pti_total_user &+ task.pti_total_system : nil,
            threads: hasTask ? task.pti_threadnum : nil,
            idleWakeups: hasUsage ? usage.ri_pkg_idle_wkups : nil,
            startTime: bsd.pbi_start_tvsec > 0 ? start : nil)
    }

    public static func snapshot() -> [ProcessSample] {
        allPIDs().compactMap(sample(pid:))
    }
}

/// Agrupa processos por aplicativo e monta a árvore (seção 8).
public struct ProcessAnalysis: Sendable {
    public struct AppGroup: Sendable, Identifiable {
        public var id: String { key }
        public var key: String
        public var name: String
        public var bundlePath: String?
        public var processes: [ProcessSample]
        /// Soma dos footprints. Footprint conta memória privada e comprimida do
        /// processo, então somar é razoável; o residente não é somado porque
        /// inclui páginas compartilhadas entre processos.
        public var footprint: UInt64 { processes.compactMap(\.footprintBytes).reduce(0, +) }
        public var helperCount: Int { max(processes.count - 1, 0) }
    }

    public var processes: [ProcessSample]

    public init(processes: [ProcessSample]) { self.processes = processes }

    public var groups: [AppGroup] {
        let byKey = Dictionary(grouping: processes) { $0.appBundlePath ?? "proc:\($0.name)" }
        return byKey.map { key, procs in
            AppGroup(key: key, name: procs[0].appName, bundlePath: procs[0].appBundlePath, processes: procs)
        }.sorted { $0.footprint > $1.footprint }
    }

    public func children(of pid: Int32) -> [ProcessSample] { processes.filter { $0.ppid == pid } }

    /// Processos cujo pai não existe mais e que foram adotados pelo launchd,
    /// excluindo serviços que já nascem filhos do launchd (binários do sistema).
    public var orphanCandidates: [ProcessSample] {
        processes.filter { p in
            p.ppid == 1 && p.appBundlePath == nil
                && !(p.path?.hasPrefix("/System/") ?? true) && !(p.path?.hasPrefix("/usr/") ?? true)
                && !(p.path?.hasPrefix("/Library/Apple/") ?? false)
        }
    }

    /// Mesmo executável rodando várias vezes (fora de navegadores, onde é normal).
    public var duplicateExecutables: [(path: String, count: Int)] {
        let byPath = Dictionary(grouping: processes.compactMap(\.path), by: { $0 }).mapValues(\.count)
        return byPath.filter { $0.value > 1 && !$0.key.contains("Helper") && !$0.key.contains("/System/") }
            .map { (path: $0.key, count: $0.value) }.sorted { $0.count > $1.count }
    }
}

/// Uso de CPU por processo a partir de duas amostras.
public struct CPUUsageTracker: Sendable {
    private var last: [Int32: (Date, UInt64)] = [:]

    public init() {}

    /// Retorna percentuais (100% = um núcleo inteiro).
    public mutating func update(with samples: [ProcessSample], at date: Date = Date()) -> [Int32: Double] {
        var out: [Int32: Double] = [:]
        var next: [Int32: (Date, UInt64)] = [:]
        // pti_total_* vem em unidades de Mach absolute time em Apple Silicon.
        let factor = Self.machTimeToNanos
        for s in samples {
            guard let t = s.cpuTimeNanos else { continue }
            next[s.pid] = (date, t)
            if let previous = last[s.pid], date > previous.0, t >= previous.1 {
                let (d0, t0) = previous
                let ns = Double(t - t0) * factor
                out[s.pid] = ns / (date.timeIntervalSince(d0) * 1_000_000_000) * 100
            }
        }
        last = next
        return out
    }

    static let machTimeToNanos: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info.denom == 0 ? 1 : Double(info.numer) / Double(info.denom)
    }()
}
