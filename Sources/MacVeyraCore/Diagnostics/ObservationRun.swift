import Foundation

/// Medições da janela selecionada pelo usuário. Os contadores indisponíveis ficam vazios.
public struct ObservationSample: Codable, Equatable, Sendable {
    public let uptime: TimeInterval
    public let usedMemory: UInt64?
    public let swap: UInt64?
    public let memoryPressure: String?
    public let appFootprint: UInt64?
    /// Percentual em que 100 representa um núcleo lógico.
    public let appCPU: Double?

    public init(uptime: TimeInterval, usedMemory: UInt64?, swap: UInt64?, memoryPressure: String?,
                appFootprint: UInt64?, appCPU: Double?) {
        self.uptime = uptime
        self.usedMemory = usedMemory
        self.swap = swap
        self.memoryPressure = memoryPressure
        self.appFootprint = appFootprint
        self.appCPU = appCPU
    }
}

public struct ObservationRun: Codable, Sendable {
    public struct Summary: Codable, Equatable, Sendable {
        public let duration: TimeInterval
        public let samples: Int
        public let continuous: Bool
        public let peakMemory: UInt64?
        public let swapChangeBytes: Double?
        public let peakAppFootprint: UInt64?
        public let meanAppCPU: Double?
        public let pressureWarnings: Int
    }

    public let schemaVersion: Int
    public let startedAt: Date
    public let macOS: String
    public let build: String
    public let machine: String
    public private(set) var samples: [ObservationSample]

    public init(startedAt: Date = Date(), macOS: String, build: String, machine: String) {
        schemaVersion = 1
        self.startedAt = startedAt
        self.macOS = macOS
        self.build = build
        self.machine = machine
        samples = []
    }

    @discardableResult
    public mutating func append(_ sample: ObservationSample) -> Bool {
        guard sample.uptime.isFinite, sample.uptime >= 0, samples.count < 180,
              samples.last.map({ sample.uptime > $0.uptime }) ?? true else { return false }
        samples.append(sample)
        return true
    }

    public var summary: Summary? {
        guard let first = samples.first, let last = samples.last, last.uptime > first.uptime else { return nil }
        var gap = false
        var weightedCPU = 0.0
        var measuredTime = 0.0
        for (previous, current) in zip(samples, samples.dropFirst()) {
            let interval = current.uptime - previous.uptime
            // A cadência nominal da interface é 5 s. Um intervalo maior pode incluir pausa.
            if interval > 12 { gap = true; continue }
            if let cpu = current.appCPU, cpu.isFinite, cpu >= 0 {
                weightedCPU += cpu * interval
                measuredTime += interval
            }
        }
        let swapChange = first.swap.flatMap { initial in last.swap.map { Double($0) - Double(initial) } }
        return Summary(duration: last.uptime - first.uptime, samples: samples.count, continuous: !gap,
                       peakMemory: samples.compactMap(\.usedMemory).max(), swapChangeBytes: swapChange,
                       peakAppFootprint: samples.compactMap(\.appFootprint).max(),
                       meanAppCPU: measuredTime > 0 ? weightedCPU / measuredTime : nil,
                       pressureWarnings: samples.filter { $0.memoryPressure == "warning" || $0.memoryPressure == "critical" }.count)
    }

    public func report() throws -> Data {
        struct Report: Encodable {
            let observation: ObservationRun
            let summary: Summary?
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(Report(observation: self, summary: summary))
    }
}
