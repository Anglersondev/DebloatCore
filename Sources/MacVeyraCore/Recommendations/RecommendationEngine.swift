import Foundation

/// Medições locais que alimentam as recomendações. Valores ausentes ficam `nil`
/// e as regras que dependem deles simplesmente não disparam.
public struct DiagnosticInput: Sendable {
    public struct AppUsage: Sendable {
        public var name: String
        public var footprintBytes: UInt64
        public var processCount: Int
        public init(name: String, footprintBytes: UInt64, processCount: Int) {
            self.name = name
            self.footprintBytes = footprintBytes
            self.processCount = processCount
        }
    }

    public var physicalMemory: UInt64
    public var memoryPressure: String?          // normal | warning | critical
    public var swapUsed: UInt64?
    public var swapGrowthPerMinute: Double?
    public var compressedBytes: UInt64?
    public var topApps: [AppUsage]
    public var activeOptionalServices: Int?     // serviços do catálogo ainda ativos
    public var aiServicesActive: Int?
    public var sipEnabled: Bool?
    public var fileVaultEnabled: Bool?
    public var lowPowerMode: Bool?
    public var thermalState: String?
    public var freeDiskBytes: Int64?
    public var totalDiskBytes: Int64?
    public var windowServerFootprint: UInt64?
    /// Quantos serviços de relatório de falha estão desligados.
    public var crashServicesOff = 0

    public init(physicalMemory: UInt64, topApps: [AppUsage] = []) {
        self.physicalMemory = physicalMemory
        self.topApps = topApps
    }
}

public struct Recommendation: Sendable, Identifiable, Hashable {
    public enum Impact: Int, Sendable, Comparable {
        case low = 1, medium, high
        public static func < (a: Impact, b: Impact) -> Bool { a.rawValue < b.rawValue }
    }
    public enum Evidence: String, Sendable { case measured, inferred }
    public enum Action: Hashable, Sendable {
        case openModule(String)
        case suggestProfile(String)
        case none
    }

    public var id: String
    public var title: LocalizedText
    public var detail: LocalizedText
    public var impact: Impact
    public var evidence: Evidence
    public var risk: RiskLevel
    public var action: Action
}

/// Recomendações por regras e medições locais, sem serviços de IA (seção 24).
/// Nunca inventa ganhos: cada texto descreve a medição que disparou a regra.
public enum RecommendationEngine {
    static let gb: Double = 1_073_741_824

    public static func evaluate(_ d: DiagnosticInput) -> [Recommendation] {
        var out: [Recommendation] = []
        func fmt(_ b: UInt64) -> String { String(format: "%.1f GB", Double(b) / gb) }

        if d.memoryPressure == "warning" || d.memoryPressure == "critical" {
            let top = d.topApps.prefix(3).map { "\($0.name) (\(fmt($0.footprintBytes)))" }.joined(separator: ", ")
            out.append(Recommendation(
                id: "memory.pressure",
                title: LocalizedText(ptBR: "Pressão de memória \(d.memoryPressure == "critical" ? "crítica" : "elevada")",
                                     en: "\(d.memoryPressure == "critical" ? "Critical" : "Elevated") memory pressure"),
                detail: LocalizedText(ptBR: "O macOS está comprimindo e paginando memória. Maiores consumidores agora: \(top). Desligar serviços de fundo opcionais reduz a disputa sem fechar seus apps.",
                                      en: "macOS is compressing and paging memory. Largest consumers now: \(top). Turning off optional background services reduces contention without closing your apps."),
                impact: .high, evidence: .measured, risk: .medium, action: .suggestProfile("multitasking")))
        }
        if let g = d.swapGrowthPerMinute, g > 50 * 1_048_576 {
            out.append(Recommendation(
                id: "memory.swap-growth",
                title: LocalizedText(ptBR: "Swap crescendo rápido", en: "Swap growing quickly"),
                detail: LocalizedText(ptBR: String(format: "O swap cresceu cerca de %.0f MB por minuto na última janela medida. Veja na tela Memória quais apps cresceram.", g / 1_048_576),
                                      en: String(format: "Swap grew about %.0f MB per minute in the last measured window. Check the Memory screen for growing apps.", g / 1_048_576)),
                impact: .high, evidence: .measured, risk: .low, action: .openModule("memory")))
        }
        if let s = d.swapUsed, Double(s) > Double(d.physicalMemory) * 0.25 {
            out.append(Recommendation(
                id: "memory.swap-large",
                title: LocalizedText(ptBR: "Swap alto", en: "High swap usage"),
                detail: LocalizedText(ptBR: "\(fmt(s)) em swap, mais de 25% da RAM. Isso aumenta escrita no SSD e latência ao alternar apps.",
                                      en: "\(fmt(s)) in swap, over 25% of RAM. This increases SSD writes and app-switching latency."),
                impact: .medium, evidence: .measured, risk: .low, action: .openModule("memory")))
        }
        for app in d.topApps where Double(app.footprintBytes) > Double(d.physicalMemory) * 0.2 {
            out.append(Recommendation(
                id: "memory.heavy-app.\(app.name)",
                title: LocalizedText(ptBR: "\(app.name) usa muita memória", en: "\(app.name) uses a lot of memory"),
                detail: LocalizedText(ptBR: "\(app.name) ocupa \(fmt(app.footprintBytes)) em \(app.processCount) processo(s). Se não estiver em uso ativo, reabri-lo costuma liberar memória acumulada.",
                                      en: "\(app.name) takes \(fmt(app.footprintBytes)) across \(app.processCount) process(es). If not in active use, relaunching it usually frees accumulated memory."),
                impact: .medium, evidence: .measured, risk: .low, action: .openModule("memory")))
        }
        if let ws = d.windowServerFootprint, ws > 2 * 1_073_741_824 {
            out.append(Recommendation(
                id: "graphics.windowserver",
                title: LocalizedText(ptBR: "WindowServer acima do normal", en: "WindowServer above normal"),
                detail: LocalizedText(ptBR: "O WindowServer usa \(fmt(ws)). Menos transparência, widgets e animações reduzem o trabalho de composição.",
                                      en: "WindowServer uses \(fmt(ws)). Less transparency, fewer widgets and animations reduce compositing work."),
                impact: .medium, evidence: .measured, risk: .low, action: .suggestProfile("low-latency")))
        }
        if let n = d.aiServicesActive, n > 0 {
            out.append(Recommendation(
                id: "ai.services",
                title: LocalizedText(ptBR: "Serviços de Apple Intelligence ativos", en: "Apple Intelligence services active"),
                detail: LocalizedText(ptBR: "\(n) serviços de IA do catálogo estão ativos. Se você não usa esses recursos, o perfil Sem IA os desliga e gera o perfil de configuração.",
                                      en: "\(n) AI services from the catalog are active. If you don't use these features, the AI Free profile turns them off and builds the configuration profile."),
                impact: .medium, evidence: .measured, risk: .medium, action: .suggestProfile("ai-free")))
        }
        if let n = d.activeOptionalServices, n > 20 {
            out.append(Recommendation(
                id: "debloat.optional",
                title: LocalizedText(ptBR: "\(n) serviços opcionais ativos", en: "\(n) optional services active"),
                detail: LocalizedText(ptBR: "Revise no Deep Debloat; o perfil Equilibrado cobre os de risco baixo e médio.",
                                      en: "Review them in Deep Debloat; the Balanced profile covers low and medium risk ones."),
                impact: .low, evidence: .measured, risk: .medium, action: .openModule("debloat")))
        }
        if let free = d.freeDiskBytes, let total = d.totalDiskBytes, total > 0, Double(free) / Double(total) < 0.1 {
            out.append(Recommendation(
                id: "storage.low",
                title: LocalizedText(ptBR: "Pouco espaço livre", en: "Low free space"),
                detail: LocalizedText(ptBR: "Menos de 10% do disco livre. Com swap ativo, o macOS precisa de espaço para paginar.",
                                      en: "Less than 10% of the disk is free. With swap in use, macOS needs room to page."),
                impact: .high, evidence: .measured, risk: .low, action: .openModule("storage")))
        }
        if d.fileVaultEnabled == false {
            out.append(Recommendation(
                id: "security.filevault",
                title: LocalizedText(ptBR: "FileVault desligado", en: "FileVault off"),
                detail: LocalizedText(ptBR: "Seus dados não estão criptografados em repouso. Ative em Ajustes do Sistema › Privacidade e Segurança.",
                                      en: "Your data isn't encrypted at rest. Turn it on in System Settings › Privacy & Security."),
                impact: .medium, evidence: .measured, risk: .low, action: .openModule("privacy")))
        }
        if d.sipEnabled == false {
            out.append(Recommendation(
                id: "security.sip",
                title: LocalizedText(ptBR: "Proteção da Integridade do Sistema desligada", en: "System Integrity Protection off"),
                detail: LocalizedText(ptBR: "O DebloatCore não exige SIP desligado. Reative-o pelo Recovery se não tiver um motivo específico.",
                                      en: "DebloatCore doesn't need SIP off. Re-enable it from Recovery unless you have a specific reason."),
                impact: .medium, evidence: .measured, risk: .low, action: .openModule("privacy")))
        }
        if d.crashServicesOff > 0 {
            out.append(Recommendation(
                id: "diagnostics.crash-reports-off",
                title: LocalizedText(ptBR: "Relatórios de falha desligados", en: "Crash reports are off"),
                detail: LocalizedText(ptBR: "Sem eles o macOS pode não registrar por que um app fechou ou o Mac travou. Veja como ligar de novo em Saúde do sistema.",
                                      en: "Without them macOS may not record why an app quit or the Mac froze. See how to turn them back on in System health."),
                impact: .medium, evidence: .measured, risk: .low, action: .openModule("health")))
        }
        if d.thermalState == "serious" || d.thermalState == "critical" {
            out.append(Recommendation(
                id: "energy.thermal",
                title: LocalizedText(ptBR: "Mac sob pressão térmica", en: "Mac under thermal pressure"),
                detail: LocalizedText(ptBR: "O macOS está limitando desempenho para controlar temperatura. Veja os processos com mais CPU.",
                                      en: "macOS is limiting performance to control temperature. Check the top CPU processes."),
                impact: .high, evidence: .measured, risk: .low, action: .openModule("cpu")))
        }
        return out.sorted { ($0.impact, $1.id) > ($1.impact, $0.id) }
    }
}
