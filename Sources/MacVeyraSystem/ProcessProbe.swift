import MacVeyraCore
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
    /// Tempo acumulado de CPU em nanossegundos.
    public var cpuTimeNanos: UInt64?
    public var threads: Int32?
    /// Despertares do processador (idle wakeups), indicador de consumo em repouso.
    public var idleWakeups: UInt64?
    public var startTime: Date?
    /// Processo "responsável" segundo o macOS (ex.: o Safari para as abas WebKit), quando difere do próprio.
    public var responsiblePID: Int32? = nil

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
    static let pathBufferSize = 4 * Int(MAXPATHLEN) // PROC_PIDPATHINFO_MAXSIZE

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

        let name = withUnsafeBytes(of: bsd.pbi_name) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        let path = executablePath(pid: pid)

        var task = proc_taskinfo()
        let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
        let hasTask = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, taskSize) == taskSize

        var usage = rusage_info_v4()
        let hasUsage = withUnsafeMutablePointer(to: &usage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        } == 0

        let start = Date(timeIntervalSince1970: TimeInterval(bsd.pbi_start_tvsec) + TimeInterval(bsd.pbi_start_tvusec) / 1_000_000)
        let cpuTime = hasTask ? nanos(task.pti_total_user &+ task.pti_total_system) : nil
        return ProcessSample(
            pid: pid,
            ppid: Int32(bsd.pbi_ppid),
            uid: bsd.pbi_uid,
            name: name.isEmpty ? (path.map { ($0 as NSString).lastPathComponent } ?? "?") : name,
            path: path,
            residentBytes: hasTask ? task.pti_resident_size : nil,
            footprintBytes: hasUsage ? usage.ri_phys_footprint : nil,
            cpuTimeNanos: cpuTime,
            threads: hasTask ? task.pti_threadnum : nil,
            idleWakeups: hasUsage ? usage.ri_pkg_idle_wkups : nil,
            startTime: bsd.pbi_start_tvsec > 0 ? start : nil,
            responsiblePID: ResponsibleProcess.pid(for: pid).flatMap { $0 == pid ? nil : $0 })
    }

    public static func snapshot() -> [ProcessSample] {
        allPIDs().compactMap(sample(pid:))
    }

    static func executablePath(pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: pathBufferSize)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0, length < buffer.count else { return nil }
        return buffer.withUnsafeBufferPointer { $0.baseAddress.flatMap { String(validatingUTF8: $0) } }
    }

    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        _ = mach_timebase_info(&info)
        return info
    }()

    private static func nanos(_ ticks: UInt64) -> UInt64? {
        guard timebase.numer > 0, timebase.denom > 0 else { return nil }
        let product = ticks.multipliedFullWidth(by: UInt64(timebase.numer))
        let denominator = UInt64(timebase.denom)
        guard product.high < denominator else { return nil }
        return denominator.dividingFullWidth(product).quotient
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
        /// Soma dos footprints disponibilizados, uma estimativa por grupo.
        public var footprint: UInt64? {
            let measured = processes.compactMap(\.footprintBytes)
            return measured.isEmpty ? nil : measured.reduce(0, +)
        }
        public var helperCount: Int { max(processes.count - 1, 0) }
    }

    public var processes: [ProcessSample]

    public init(processes: [ProcessSample]) { self.processes = processes }

    public var groups: [AppGroup] {
        let byPID = Dictionary(processes.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        // Serviços XPC sem app próprio (abas WebKit, por exemplo) contam para o app responsável.
        func key(_ p: ProcessSample) -> String {
            if p.appBundlePath == nil, let r = p.responsiblePID, let owner = byPID[r]?.appBundlePath { return owner }
            return p.appBundlePath ?? p.path ?? "pid:\(p.pid)"
        }
        let byKey = Dictionary(grouping: processes, by: key)
        return byKey.map { key, procs in
            let owner = procs.first { $0.appBundlePath == key } ?? procs[0]
            return AppGroup(key: key, name: owner.appName, bundlePath: owner.appBundlePath, processes: procs)
        }.sorted { ($0.footprint ?? 0, $0.key) > ($1.footprint ?? 0, $1.key) }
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
    private var last: [Int32: (start: Date, nanos: UInt64)] = [:]
    private var lastUptime: TimeInterval?

    public init() {}

    /// Retorna percentuais (100% = um núcleo inteiro).
    public mutating func update(with samples: [ProcessSample], at uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> [Int32: Double] {
        var out: [Int32: Double] = [:]
        var next: [Int32: (Date, UInt64)] = [:]
        let seconds = lastUptime.map { uptime - $0 } ?? 0
        for s in samples {
            guard let t = s.cpuTimeNanos, let start = s.startTime else { continue }
            next[s.pid] = (start, t)
            if let previous = last[s.pid], previous.start == start, seconds > 0, t >= previous.nanos {
                out[s.pid] = Double(t - previous.nanos) / (seconds * 1_000_000_000) * 100
            }
        }
        last = next
        lastUptime = uptime
        return out
    }

}

/// `responsibility_get_pid_responsible_for_pid` não é API pública: é resolvida em tempo de execução
/// e, se não existir, o agrupamento volta a usar só o caminho do executável.
enum ResponsibleProcess {
    private typealias Fn = @convention(c) (pid_t) -> pid_t
    private static let fn: Fn? = {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(sym, to: Fn.self)
    }()

    static func pid(for pid: Int32) -> Int32? {
        guard let fn else { return nil }
        let r = fn(pid)
        return r > 0 ? r : nil
    }
}

extension ProcessProbe {
    /// Argumentos de um processo da própria conta (KERN_PROCARGS2). Ficam só na memória.
    public static func arguments(_ pid: Int32) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size > 4 else { return nil }
        let argc = buf.withUnsafeBytes { $0.load(as: Int32.self) }
        var i = 4
        while i < size && buf[i] != 0 { i += 1 }
        while i < size && buf[i] == 0 { i += 1 }
        var args: [String] = []
        while args.count < argc && i < size {
            let start = i
            while i < size && buf[i] != 0 { i += 1 }
            args.append(String(decoding: buf[start..<i], as: UTF8.self))
            i += 1
        }
        return args
    }

    /// Pasta de trabalho atual do processo.
    public static func workingDirectory(_ pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let s = withUnsafeBytes(of: info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return s.isEmpty ? nil : s
    }

    /// Fatos para o detector de vazamentos, só dos processos da própria conta.
    public static func facts(_ samples: [ProcessSample], cpu: [Int32: Double], now: Date = Date()) -> [ProcessFacts] {
        let uid = getuid()
        return samples.filter { $0.uid == uid }.map { s in
            let path = s.path ?? ""
            let inApp = s.appBundlePath != nil
            let needsArgs = !inApp && !LeakDetector.isShippedWithMacOS(path)
            return ProcessFacts(pid: s.pid, ppid: s.ppid, uid: s.uid, name: s.name, path: path, isAppBundle: inApp,
                                footprint: s.footprintBytes ?? 0, resident: s.residentBytes ?? 0,
                                age: s.startTime.map { now.timeIntervalSince($0) } ?? 0, cpuPercent: cpu[s.pid],
                                workingDirectory: (LeakDetector.isDevRuntime(s.name) && !inApp) || AgentKind.detect(path: path, name: s.name, arguments: []) != nil ? workingDirectory(s.pid) : nil,
                                arguments: needsArgs ? (arguments(s.pid) ?? []) : [])
        }
    }

    /// Encerra (SIGTERM) um processo da própria conta, conferindo que é o mesmo processo
    /// da amostra (mesmo início) para não atingir um PID reaproveitado.
    public static func terminate(pid: Int32, startedAt: Date?) throws {
        guard let current = sample(pid: pid) else { return }
        guard current.uid == getuid(), pid > 1, pid != getpid() else {
            throw BackendError.unsupported("processo de outro usuário ou protegido")
        }
        if let startedAt, let now = current.startTime, abs(now.timeIntervalSince(startedAt)) > 1 {
            throw BackendError.commandFailed("o processo já foi encerrado e o número foi reaproveitado")
        }
        guard kill(pid, SIGTERM) == 0 else { throw BackendError.commandFailed(String(cString: strerror(errno))) }
    }
}
