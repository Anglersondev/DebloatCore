import Foundation
import MacVeyraCore
import MacVeyraSystem

// macveyra — interface de linha de comando do MacVeyra.
// Leituras e simulações são livres; aplicar exige --apply explícito.

let args = Array(CommandLine.arguments.dropFirst())

func gb(_ b: UInt64) -> String { String(format: "%.2f GB", Double(b) / 1_073_741_824) }
func fail(_ m: String) -> Never { FileHandle.standardError.write(Data("erro: \(m)\n".utf8)); exit(1) }

func usage() {
    print("""
    \(AppIdentity.name) \(AppIdentity.version) — \(AppIdentity.subtitle)

    Uso:
      macveyra info                       Mac, chip, memória e macOS
      macveyra memory                     memória detalhada e pressão
      macveyra top [n]                    apps que mais usam memória
      macveyra security                   SIP, FileVault e Gatekeeper
      macveyra recommend                  recomendações a partir de medições
      macveyra catalog [categoria]        serviços do catálogo e estado atual
      macveyra profiles                   perfis disponíveis
      macveyra plan <perfil>              simula um perfil (nada é alterado)
      macveyra apply <perfil> --apply     aplica a parte do usuário de um perfil
      macveyra history                    transações registradas
      macveyra restore <id-transação>     desfaz uma transação
      macveyra mobileconfig <perfil> <arquivo.mobileconfig>
    """)
}

guard let cmd = args.first else { usage(); exit(0) }
let catalog: Catalog
do { catalog = try Catalog.loadBundled() } catch { fail("catálogo: \(error)") }

func backendAndPlanner() -> (LiveSystemBackend, OperationPlanner) {
    let backend = LiveSystemBackend()
    let sip = SecurityProbe.sip()
    let ctx = SystemContext(sipEnabled: sip == .unknown ? nil : sip == .enabled)
    let validator = OperationValidator(pathPolicy: PathPolicy(home: NSHomeDirectory()))
    return (backend, OperationPlanner(validator: validator, context: ctx))
}

func profile(_ id: String) -> OptimizationProfile {
    guard let p = BuiltInProfiles.all(catalog).first(where: { $0.id == id }) else { fail("perfil desconhecido: \(id)") }
    return p
}

func printPlan(_ plan: OperationPlan) {
    print("Plano: \(plan.title)")
    print("  executar: \(plan.executable.count)  já aplicados: \(plan.skipped.count)  bloqueados: \(plan.blocked.count)")
    for s in plan.executable { print("  + [\(s.risk.rawValue)] \(s.operation.displayCommand)") }
    for s in plan.blocked { print("  × \(s.operation.subjectKey): \(s.explanation ?? "")") }
}

switch cmd {
case "info":
    let i = SystemInfoProbe.read()
    print("\(i.model) · \(i.chip)")
    print("macOS \(i.macOS) (\(i.build)) · \(gb(i.physicalMemory)) de RAM · \(i.logicalCPUs) núcleos lógicos")
    if let p = i.performanceCores, let e = i.efficiencyCores { print("Núcleos: \(p) de desempenho, \(e) de eficiência") }
case "memory":
    guard let m = MemoryProbe.snapshot() else { fail("não foi possível ler a memória") }
    print("Pressão: \(m.pressure.rawValue)")
    print("Física \(gb(m.physical)) · usada \(gb(m.used)) · apps \(gb(m.appMemory)) · wired \(gb(m.wired)) · comprimida \(gb(m.compressed))")
    print("Cache de arquivos \(gb(m.fileBacked)) · descartável \(gb(m.purgeable)) · livre \(gb(m.free))")
    print("Swap \(gb(m.swapUsed)) de \(gb(m.swapTotal)) · swapouts \(m.swapouts) · pageouts \(m.pageouts)")
    if let r = m.compressionRatio { print(String(format: "Taxa de compressão %.1fx", r)) }
case "top":
    let n = args.count > 1 ? Int(args[1]) ?? 15 : 15
    for g in ProcessAnalysis(processes: ProcessProbe.snapshot()).groups.prefix(n) {
        let size = gb(g.footprint)
        print(String(repeating: " ", count: max(0, 10 - size.count)) + size + "  \(g.processes.count) proc  \(g.name)")
    }
case "security":
    let s = SecurityProbe.read()
    print("SIP: \(s.sip.rawValue) · FileVault: \(s.fileVault.rawValue) · Gatekeeper: \(s.gatekeeper.rawValue)")
case "recommend":
    let m = MemoryProbe.snapshot()
    let groups = ProcessAnalysis(processes: ProcessProbe.snapshot()).groups
    let sec = SecurityProbe.read()
    var d = DiagnosticInput(physicalMemory: ProcessInfo.processInfo.physicalMemory,
                            topApps: groups.prefix(10).map { .init(name: $0.name, footprintBytes: $0.footprint, processCount: $0.processes.count) })
    d.memoryPressure = m?.pressure.rawValue
    d.swapUsed = m?.swapUsed
    d.sipEnabled = sec.sip == .unknown ? nil : sec.sip == .enabled
    d.fileVaultEnabled = sec.fileVault == .unknown ? nil : sec.fileVault == .enabled
    d.windowServerFootprint = groups.first { $0.name == "WindowServer" }?.footprint
    let r = RecommendationEngine.evaluate(d)
    if r.isEmpty { print("Nenhuma recomendação: as medições atuais não indicam problemas.") }
    for x in r { print("• \(x.title.localized)\n  \(x.detail.localized)") }
case "catalog":
    let backend = LiveSystemBackend()
    let filter = args.count > 1 ? args[1] : nil
    for s in catalog.services where filter == nil || s.category == filter {
        let domains = backend.serviceDomains(label: s.label)
        let state: String
        if domains.isEmpty { state = "ausente" } else {
            let disabled = domains.compactMap { try? backend.isServiceDisabled(label: s.label, domain: $0) }
            state = disabled.contains(true) ? "desativado" : "ativo"
        }
        print("\(s.label)  [\(s.category), \(s.risk.rawValue)\(s.requiresSIPDisabled ? ", SIP" : "")]  \(state)")
    }
case "profiles":
    for p in BuiltInProfiles.all(catalog) {
        print("\(p.id): \(p.name.localized) — \(p.disabledServices.count) serviços, \(p.tweaks.count) ajustes, \(p.disabledAIFeatures.count) recursos de IA")
    }
case "plan", "apply":
    guard args.count > 1 else { fail("informe o perfil") }
    let p = profile(args[1])
    let (backend, planner) = backendAndPlanner()
    let plan = planner.plan(title: p.name.localized, profileID: p.id,
                            requests: ProfileCompiler(catalog: catalog).operations(for: p, backend: backend), backend: backend)
    printPlan(plan)
    if let mc = ProfileCompiler(catalog: catalog).mobileConfigRequest(for: p) {
        print("  Perfil de configuração: \(mc.disabledAIFeatures.count) recursos de IA e \(mc.tweaks.count) ajustes (exporte com `macveyra mobileconfig \(p.id) arquivo.mobileconfig`)")
    }
    if cmd == "apply" {
        guard args.contains("--apply") else { print("Simulação apenas. Repita com --apply para executar."); exit(0) }
        if p.id.hasPrefix("extreme") { print("Atenção: perfil Extremo. Revise a lista acima.") }
        do {
            let exec = OperationExecutor(backend: backend, journal: try TransactionJournal.defaultJournal(), validator: planner.validator)
            let r = try exec.apply(plan)
            print("Transação \(r.transaction.id.uuidString): \(r.verified) verificadas, \(r.failed.count) falhas, estado \(r.transaction.state.rawValue)")
        } catch { fail("\(error)") }
    }
case "history":
    do {
        let j = try TransactionJournal.defaultJournal()
        for t in j.all().transactions {
            print("\(t.id.uuidString)  \(t.createdAt)  \(t.kind.rawValue)  \(t.state.rawValue)  \(t.title) (\(t.entries.count) itens)")
        }
    } catch { fail("\(error)") }
case "restore":
    guard args.count > 1, let id = UUID(uuidString: args[1]) else { fail("informe o id da transação") }
    let (backend, planner) = backendAndPlanner()
    do {
        let r = try OperationExecutor(backend: backend, journal: try TransactionJournal.defaultJournal(), validator: planner.validator)
            .restore(transactionID: id)
        print("Restauração: \(r.verified) itens verificados, \(r.failed.count) falhas")
    } catch { fail("\(error)") }
case "mobileconfig":
    guard args.count > 2 else { fail("uso: macveyra mobileconfig <perfil> <arquivo>") }
    let p = profile(args[1])
    guard let req = ProfileCompiler(catalog: catalog).mobileConfigRequest(for: p) else { fail("este perfil não tem itens de perfil de configuração") }
    do {
        let out = try MobileConfigBuilder(catalog: catalog).build(req)
        let issues = MobileConfigValidator.validate(out.data)
        guard !issues.contains(where: { $0.severity == .error }) else { fail("perfil inválido: \(issues)") }
        try out.data.write(to: URL(fileURLWithPath: args[2]))
        print("Gerado: \(args[2])")
        out.summary.forEach { print("  - \($0)") }
        print(MobileConfigBuilder.installInstructions.localized)
    } catch { fail("\(error)") }
default:
    usage()
    exit(1)
}
