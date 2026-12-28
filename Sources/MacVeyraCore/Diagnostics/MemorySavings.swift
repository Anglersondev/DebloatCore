import Foundation

/// Uma medição da memória do Mac, feita só quando a pessoa pede. Fica guardada no disco para
/// comparar depois de reiniciar: a maioria dos serviços só sai da memória no reinício.
public struct SavingsSnapshot: Codable, Equatable, Sendable {
    public var date: Date
    /// Segundos desde que o Mac foi ligado.
    public var uptime: TimeInterval
    public var macOS: String
    public var physical: UInt64
    /// Apps + wired + comprimida, sem o próprio DebloatCore.
    public var used: UInt64
    /// Quanto a memória usada variou durante a própria medição.
    public var spread: UInt64
    public var swapUsed: UInt64?
    public var pressure: String
    public var processCount: Int
    /// Serviços do catálogo em execução → memória de cada um. `nil` quando não foi possível medir.
    public var services: [String: UInt64]?
    /// Serviços do catálogo que estavam desligados no launchd.
    public var disabled: Set<String>
    /// Identificadores dos apps abertos: apps diferentes mudam o total mais que qualquer serviço.
    public var openApps: Set<String>

    public init(date: Date, uptime: TimeInterval, macOS: String, physical: UInt64, used: UInt64, spread: UInt64 = 0, swapUsed: UInt64?,
                pressure: String, processCount: Int, services: [String: UInt64]?, disabled: Set<String>, openApps: Set<String>) {
        self.date = date
        self.uptime = uptime
        self.macOS = macOS
        self.physical = physical
        self.used = used
        self.spread = spread
        self.swapUsed = swapUsed
        self.pressure = pressure
        self.processCount = processCount
        self.services = services
        self.disabled = disabled
        self.openApps = openApps
    }

    public var servicesTotal: UInt64? { services.map { $0.values.reduce(0, +) } }

    /// Desligados que continuam na memória: já estavam abertos, ou o SIP fez o macOS ignorar o pedido.
    public var disabledStillRunning: [String: UInt64] {
        (services ?? [:]).filter { disabled.contains($0.key) }
    }

    /// Valor do meio: uma leitura feita durante um pico não decide o resultado.
    public static func median(_ values: [UInt64]) -> UInt64? {
        guard !values.isEmpty else { return nil }
        return values.sorted()[values.count / 2]
    }
}

/// Compara uma medição sem debloat com outra com debloat, sem depender da ordem em que foram feitas.
public struct SavingsComparison: Equatable, Sendable {
    public enum Verdict: Equatable, Sendable { case saves, noRealDifference, usesMore }
    public enum Caveat: Equatable, Sendable {
        case differentApps(Int)
        case differentUptime
        case justStarted
        case differentMacOS
        case servicesNotMeasured
    }

    public let without: SavingsSnapshot
    public let with: SavingsSnapshot

    public init(without: SavingsSnapshot, with: SavingsSnapshot) {
        self.without = without
        self.with = with
    }

    /// Serviços que rodavam sem o debloat, foram desligados e não estão mais na memória.
    public var released: [(label: String, bytes: UInt64)] {
        guard let old = without.services, let new = with.services else { return [] }
        return old.filter { new[$0.key] == nil && with.disabled.contains($0.key) && !without.disabled.contains($0.key) }
            .map { (label: $0.key, bytes: $0.value) }
            .sorted { ($1.bytes, $0.label) < ($0.bytes, $1.label) }
    }

    public var releasedTotal: UInt64 { released.reduce(0) { $0 + $1.bytes } }

    /// Positivo: o Mac usa menos memória com o debloat.
    public var usedSaving: Int64 { Int64(clamping: without.used) - Int64(clamping: with.used) }
    public var swapSaving: Int64? {
        guard let a = without.swapUsed, let b = with.swapUsed else { return nil }
        return Int64(clamping: a) - Int64(clamping: b)
    }

    /// A memória oscila sozinha, e mais ainda com o Mac ocupado. Abaixo disto a diferença não prova nada.
    public var noise: UInt64 { max(256 * 1_048_576, with.physical / 50, without.spread + with.spread) }

    public var verdict: Verdict {
        if usedSaving > Int64(clamping: noise) { return .saves }
        if usedSaving < -Int64(clamping: noise) { return .usesMore }
        return .noRealDifference
    }

    /// Motivos para não confiar no total. Sem nenhum, as duas medições são comparáveis.
    public var caveats: [Caveat] {
        var out: [Caveat] = []
        let apps = without.openApps.symmetricDifference(with.openApps).count
        if apps > 0 { out.append(.differentApps(apps)) }
        let shorter = min(without.uptime, with.uptime), longer = max(without.uptime, with.uptime)
        if shorter < 300 { out.append(.justStarted) }
        if longer - shorter > 1800, longer > shorter * 2 { out.append(.differentUptime) }
        if without.macOS != with.macOS { out.append(.differentMacOS) }
        if without.services == nil || with.services == nil { out.append(.servicesNotMeasured) }
        return out
    }

    public static func == (a: Self, b: Self) -> Bool { a.without == b.without && a.with == b.with }
}

/// As duas medições guardadas.
public struct SavingsRecord: Codable, Equatable, Sendable {
    public var without: SavingsSnapshot?
    public var with: SavingsSnapshot?

    public init(without: SavingsSnapshot? = nil, with: SavingsSnapshot? = nil) {
        self.without = without
        self.with = with
    }

    public var comparison: SavingsComparison? {
        guard let without, let with else { return nil }
        return SavingsComparison(without: without, with: with)
    }

    public static func fileURL(directory: URL = AppIdentity.supportDirectory()) -> URL {
        directory.appendingPathComponent("MemorySavings.json")
    }

    public static func load(from url: URL = fileURL()) -> SavingsRecord {
        guard let data = try? Data(contentsOf: url),
              let record = try? JSONDecoder().decode(SavingsRecord.self, from: data) else { return SavingsRecord() }
        return record
    }

    public func save(to url: URL = fileURL()) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

/// Quanto um plano pode liberar: só o que está na memória agora e que o plano consegue desligar.
public struct SavingsEstimate: Equatable, Sendable {
    public var running: Int
    public var bytes: UInt64
    /// Já desligados: um perfil aplicado antes não tem mais o que liberar.
    public var alreadyOff: Int
    /// Memória dos serviços do perfil que o SIP, a senha ou a proteção do app impedem de desligar.
    public var blockedBytes: UInt64

    public init(plan: OperationPlan, services: [String: UInt64]) {
        func labels(_ steps: [PlannedStep]) -> Set<String> {
            Set(steps.compactMap { step in
                if case .disableService(let label, _) = step.operation { return label }
                return nil
            })
        }
        let changing = labels(plan.executable)
        let sizes = changing.compactMap { services[$0] }
        running = sizes.count
        bytes = sizes.reduce(0, +)
        alreadyOff = labels(plan.skipped).count
        blockedBytes = labels(plan.blocked).subtracting(changing).compactMap { services[$0] }.reduce(0, +)
    }
}

/// Leitura das ferramentas do macOS que ligam processo, serviço e memória.
public enum ServiceMemoryParser {
    /// `launchctl print <domínio>`: PID → rótulo dos serviços em execução.
    public static func runningServices(_ text: String) -> [Int32: String] {
        var out: [Int32: String] = [:]
        var inside = false
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !inside { inside = trimmed == "services = {"; continue }
            if trimmed == "}" { break }
            let fields = trimmed.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 3, let pid = Int32(fields[0]), pid > 0, let label = fields.last else { continue }
            out[pid] = String(label)
        }
        return out
    }

    /// `top -l 1 -stats pid,mem`: PID → memória, como no Monitor de Atividade.
    public static func footprints(_ text: String) -> [Int32: UInt64] {
        var out: [Int32: UInt64] = [:]
        for line in text.split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count == 2, let pid = Int32(fields[0]), let bytes = size(fields[1]) else { continue }
            out[pid] = bytes
        }
        return out
    }

    static func size(_ text: Substring) -> UInt64? {
        let clean = text.trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
        guard let unit = clean.last, let value = Double(clean.dropLast()), value.isFinite, value >= 0, value < 1e12 else { return nil }
        let scale: Double
        switch unit {
        case "B": scale = 1
        case "K": scale = 1_024
        case "M": scale = 1_048_576
        case "G": scale = 1_073_741_824
        default: return nil
        }
        return UInt64(value * scale)
    }
}
