import Foundation
import MacVeyraCore
import MacVeyraSystem

// Interface de linha de comando do DebloatCore.
// Leituras e prévias são livres; aplicar exige --apply explícito.

let args = Array(CommandLine.arguments.dropFirst())
let commandName = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent

func gb(_ b: UInt64?) -> String { b.map { String(format: "%.2f GiB", Double($0) / 1_073_741_824) } ?? "indisponível" }
func fail(_ m: String) -> Never { FileHandle.standardError.write(Data("erro: \(m)\n".utf8)); exit(1) }

func usage() {
    print("""
    \(AppIdentity.name) \(AppIdentity.displayVersion) — \(AppIdentity.subtitle)

    Uso:
      \(commandName) info                       Mac, chip, memória e macOS
      \(commandName) memory                     memória detalhada e pressão
      \(commandName) top [n]                    apps que mais usam memória
      \(commandName) security                   SIP, FileVault e Gatekeeper
      \(commandName) sip-guide [disable|enable] passos para desligar ou religar o SIP (o app nunca altera o SIP)
      \(commandName) recommend                  recomendações a partir de medições
      \(commandName) catalog [categoria]        serviços do catálogo e estado atual
      \(commandName) profiles                   perfis disponíveis
      \(commandName) plan <perfil>              mostra o que um perfil muda (nada é alterado)
      \(commandName) apply <perfil> --apply     aplica a parte do usuário de um perfil
      \(commandName) history                    transações registradas
      \(commandName) restore <id-transação>     desfaz uma transação
      \(commandName) recover <id> --recover     recupera uma transação interrompida
      \(commandName) mobileconfig <perfil> <arquivo.mobileconfig>
      \(commandName) ai-models [--remove <id>...] modelos da Apple Intelligence baixados (EXPERIMENTAL)
      \(commandName) savings [without|with|clear] mede a RAM sem e com debloat e compara
      \(commandName) factory-defaults [--apply]  volta ao padrão do macOS sem backup
      \(commandName) leaks                      agentes de IA abertos, MCP repetidos e prováveis vazamentos
      \(commandName) reapply [--apply]          reativa as desativações do usuário que o macOS desfez
      \(commandName) keep-profile [on|off]      liga/desliga a reaplicação automática ao iniciar sessão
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
    guard let n = args.count > 1 ? Int(args[1]) : 15, n > 0 else { fail("informe uma quantidade positiva") }
    for g in ProcessAnalysis(processes: ProcessProbe.snapshot()).groups.prefix(n) {
        let size = gb(g.footprint)
        print(String(repeating: " ", count: max(0, 10 - size.count)) + size + "  \(g.processes.count) proc  \(g.name)")
    }
case "security":
    let s = SecurityProbe.read()
    print("SIP: \(s.sip.rawValue) · FileVault: \(s.fileVault.rawValue) · Gatekeeper: \(s.gatekeeper.rawValue)")
case "sip-guide":
    let dir = SIPGuide.Direction(rawValue: args.dropFirst().first ?? "disable") ?? { fail("use disable ou enable") }()
    if dir == .disable {
        print("O que muda com o SIP desligado:")
        for r in SIPGuide.risks { print("  ! \(r.ptBR)") }
        print("")
    }
    print("Passos (modo de recuperação):")
    for (i, s) in SIPGuide.steps(dir).enumerated() { print("  \(i + 1). \(s.ptBR)") }
    print("\nObservações:")
    for n in SIPGuide.notes { print("  - \(n.ptBR)") }
    let sip = SecurityProbe.sip()
    print("\nSIP agora: \(sip.rawValue)")

case "recommend":
    let m = MemoryProbe.snapshot()
    let processes = ProcessProbe.snapshot()
    let groups = ProcessAnalysis(processes: processes).groups
    let sec = SecurityProbe.read()
    let topApps: [DiagnosticInput.AppUsage] = groups.prefix(10).compactMap { group in
        group.footprint.map { .init(name: group.name, footprintBytes: $0, processCount: group.processes.count) }
    }
    var d = DiagnosticInput(physicalMemory: ProcessInfo.processInfo.physicalMemory, topApps: topApps)
    d.memoryPressure = m?.pressure.rawValue
    d.swapUsed = m?.swapUsed
    d.sipEnabled = sec.sip == .unknown ? nil : sec.sip == .enabled
    d.fileVaultEnabled = sec.fileVault == .unknown ? nil : sec.fileVault == .enabled
    d.windowServerFootprint = GraphicsProbe.windowServer(in: processes)?.footprintBytes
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
            let disabled = domains.map { try? backend.isServiceDisabled(label: s.label, domain: $0) }
            if disabled.contains(nil) { state = "desconhecido" }
            else if disabled.allSatisfy({ $0 == true }) { state = "desativado" }
            else if disabled.allSatisfy({ $0 == false }) { state = "habilitado" }
            else { state = "misto" }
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
    let plan = ProfileCompiler(catalog: catalog).plan(for: p, with: planner, backend: backend)
    printPlan(plan)
    if let mc = ProfileCompiler(catalog: catalog).mobileConfigRequest(for: p) {
        print("  Perfil de configuração: \(mc.disabledAIFeatures.count) recursos de IA e \(mc.tweaks.count) ajustes (exporte com `\(commandName) mobileconfig \(p.id) arquivo.mobileconfig`)")
    }
    if cmd == "apply" {
        guard args.contains("--apply") else { print("Nada foi alterado. Repita com --apply para executar."); exit(0) }
        if p.id.hasPrefix("extreme") { print("Atenção: perfil Extremo. Revise a lista acima.") }
        do {
            let exec = OperationExecutor(backend: backend, journal: try TransactionJournal.defaultJournal(), validator: planner.validator)
            let r = try exec.apply(plan)
            print("Transação \(r.transaction.id.uuidString): \(r.verified) verificadas, \(r.failed.count) falhas, estado \(r.transaction.state.rawValue)")
            if r.transaction.state != .committed { exit(1) }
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
        if r.transaction.state != .committed { exit(1) }
    } catch { fail("\(error)") }
case "recover":
    guard args.count == 3, let id = UUID(uuidString: args[1]), args[2] == "--recover" else {
        fail("uso: \(commandName) recover <id-transação> --recover")
    }
    let (backend, planner) = backendAndPlanner()
    do {
        let executor = OperationExecutor(backend: backend, journal: try TransactionJournal.defaultJournal(), validator: planner.validator)
        let result = try executor.recoverInterrupted(id)
        print("Recuperação \(id.uuidString): \(result.transaction.state.rawValue)")
        if result.transaction.state == .recoveryNeeded || result.transaction.state == .failed { exit(1) }
    } catch { fail("\(error)") }
case "mobileconfig":
    guard args.count > 2 else { fail("uso: \(commandName) mobileconfig <perfil> <arquivo>") }
    let p = profile(args[1])
    guard let req = ProfileCompiler(catalog: catalog).mobileConfigRequest(for: p) else { fail("este perfil não tem itens de perfil de configuração") }
    do {
        let out = try MobileConfigBuilder(catalog: catalog).build(req)
        let issues = MobileConfigValidator.validate(out.data)
        guard !issues.contains(where: { $0.severity == .error }) else { fail("perfil inválido: \(issues)") }
        try out.data.write(to: URL(fileURLWithPath: args[2]))
        print("Gerado: \(args[2])")
        out.summary.forEach { print("  - \($0)") }
        out.warnings.forEach { print("  ! \($0)") }
        print(MobileConfigBuilder.installInstructions.localized)
    } catch { fail("\(error)") }
case "ai-models":
    print("EXPERIMENTAL: usa uma interface privada da Apple. Serviço disponível: \(AIModelStore.isAvailable ? "sim" : "não")")
    for s in AIModelStore.status(catalog) {
        print("  \(s.modelSet.id): \(s.modelSet.title.localized) — \(s.isPresent == false ? "não baixado" : s.bytes.map { gb(UInt64($0)) } ?? (s.isPresent == true ? "baixado, tamanho não informado" : "não informado"))")
    }
    if let i = args.firstIndex(of: "--remove") {
        let ids = Array(args[(i + 1)...])
        let known = Set(catalog.aiModelSets.map(\.id))
        guard !ids.isEmpty, ids.allSatisfy(known.contains) else { fail("informe ids do catálogo: \(known.sorted().joined(separator: ", "))") }
        do {
            let accepted = try AIModelStore.remove(catalog.aiModelSets.filter { ids.contains($0.id) })
            print(accepted == 0 ? "Nenhum modelo baixado nos conjuntos escolhidos." :
                    "\(accepted) pedido(s) aceito(s). O macOS apaga os arquivos no próprio ritmo.")
        } catch { fail(error.localizedDescription) }
    }
case "leaks":
    var tracker = CPUUsageTracker()
    _ = tracker.update(with: ProcessProbe.snapshot())
    Thread.sleep(forTimeInterval: 1)
    let snap = ProcessProbe.snapshot()
    let facts = ProcessProbe.facts(snap, cpu: tracker.update(with: snap))
    let sessions = LeakDetector.sessions(facts)
    print("Agentes de IA abertos: \(sessions.count)")
    for s in sessions {
        print("  \(s.kind.rawValue) · \(s.project): \(s.members.count) processos, \(gb(s.totalFootprint))" + (s.toolServers.isEmpty ? "" : " · MCP: \(Set(s.toolServers.map(\.name)).sorted().joined(separator: ", "))"))
    }
    for d in LeakDetector.duplicatedToolServers(sessions) {
        print("  MCP repetido: \(d.name) — \(d.processCount) cópias em \(d.sessionCount) sessões, \(gb(d.totalFootprint))")
    }
    let findings = LeakDetector.findings(facts, uid: getuid(), selfPID: getpid())
    print("Prováveis vazamentos: \(findings.count)")
    for f in findings { print("  \(f.process.name) (PID \(f.process.pid)) \(gb(f.process.footprint)): \(f.reason.explanation.localized)") }
case "savings":
    var record = SavingsRecord.load()
    let action = args.dropFirst().first
    if let action {
        do {
            switch action {
            case "without": record.without = try SavingsProbe.measure(catalog: catalog, backend: LiveSystemBackend())
            case "with": record.with = try SavingsProbe.measure(catalog: catalog, backend: LiveSystemBackend())
            case "clear": record = SavingsRecord()
            default: fail("use without, with ou clear")
            }
            try record.save()
        } catch { fail(error.localizedDescription) }
    }
    for (name, value) in [("Sem debloat", record.without), ("Com debloat", record.with)] {
        guard let v = value else { print("\(name): não medido"); continue }
        print("\(name): \(gb(v.used)) usados · \(v.services.map { "\($0.count) serviços opcionais, \(gb(v.servicesTotal))" } ?? "serviços não medidos") · \(v.processCount) processos · \(v.date)")
        let stuck = v.disabledStillRunning
        if !stuck.isEmpty { print("  \(stuck.count) desligados ainda abertos (\(gb(stuck.values.reduce(0, +))))") }
    }
    if let c = record.comparison {
        let size = gb(c.usedSaving.magnitude)
        switch c.verdict {
        case .saves: print("Resultado: o Mac usa \(size) a menos com o debloat")
        case .noRealDifference: print("Resultado: sem diferença real no total (\(size))")
        case .usesMore: print("Resultado: o Mac usa \(size) a mais nesta medição")
        }
        print("Liberado por serviços desligados: \(gb(c.releasedTotal)) em \(c.released.count)")
        if !c.caveats.isEmpty { print("Atenção: condições diferentes entre as medições (\(c.caveats.map { "\($0)" }.joined(separator: ", ")))") }
    }
case "factory-defaults":
    if let extra = args.dropFirst().first(where: { $0 != "--apply" }) { fail("opção desconhecida: \(extra)") }
    let (backend, planner) = backendAndPlanner()
    do {
        let journal = try TransactionJournal.defaultJournal()
        let request = FactoryDefaults.request(catalog: catalog, transactions: journal.all().transactions, backend: backend)
        let plan = planner.plan(title: FactoryDefaults.transactionTitle.localized,
                                requests: request.operations.map { ($0, .low, nil) }, backend: backend)
        printPlan(plan)
        if OtherDebloatTool.isInstalled { print("Atenção: o mac-os-debloat desliga os serviços de novo. Rode antes: \(OtherDebloatTool.removalCommand)") }
        if let command = request.systemCommand { print("Serviços do sistema (\(request.systemServices.count)), com senha de administrador:\n  \(command)") }
        guard !plan.executable.isEmpty || !plan.skipped.isEmpty else { print("Nada a restaurar na sua conta."); exit(0) }
        guard args.contains("--apply") else { print("Nada foi alterado. Repita com --apply para voltar ao padrão."); exit(0) }
        let r = try OperationExecutor(backend: backend, journal: journal, validator: planner.validator).apply(plan, policy: .continueOnFailure)
        print("Transação \(r.transaction.id.uuidString): \(r.verified) no padrão, \(r.failed.count) falhas. Reinicie o Mac.")
        if !r.failed.isEmpty { exit(1) }
    } catch { fail("\(error)") }
case "reapply":
    let (backend, planner) = backendAndPlanner()
    do {
        let journal = try TransactionJournal.defaultJournal()
        // Mantém o registro do agente pequeno.
        if let size = try? FileManager.default.attributesOfItem(atPath: LoginAgent.logURL.path)[.size] as? Int, size > 256_000 {
            try? Data().write(to: LoginAgent.logURL)
        }
        let plan = ProfileGuard.plan(transactions: journal.all().transactions, catalog: catalog, planner: planner, backend: backend)
        print("\(Date()) — \(plan.steps.count) desativações registradas, \(plan.skipped.count) continuam ativas, \(plan.executable.count) foram desfeitas pelo macOS, \(plan.blocked.count) bloqueadas")
        for s in plan.executable { print("  reaplicar: \(s.operation.displayCommand)") }
        for s in plan.blocked { print("  × \(s.operation.subjectKey): \(s.explanation ?? "")") }
        guard !plan.executable.isEmpty else { exit(0) }
        guard args.contains("--apply") else { print("Nada foi alterado. Repita com --apply para reaplicar."); exit(0) }
        let r = try OperationExecutor(backend: backend, journal: journal, validator: planner.validator)
            .apply(plan, policy: .continueOnFailure)
        print("Transação \(r.transaction.id.uuidString): \(r.verified) reaplicadas, \(r.failed.count) falhas")
        if !r.failed.isEmpty { exit(1) }
    } catch { fail("\(error)") }
case "keep-profile":
    switch args.dropFirst().first {
    case "on":
        let helper = LoginAgent.bundledHelper()
            ?? URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        do { try LoginAgent.install(helper: helper); print("Ligado: \(LoginAgent.plistURL().path)") } catch { fail("\(error)") }
    case "off":
        do { try LoginAgent.uninstall(); print("Desligado.") } catch { fail("\(error)") }
    default:
        switch LoginAgent.status() {
        case .notInstalled: print("Desligado.")
        case .installed(let h): print("Ligado (\(h)).")
        case .needsUpdate: print("Rode `\(commandName) keep-profile on` para atualizar o item em segundo plano.")
        case .broken(let h): print("Quebrado: o helper \(h) não existe mais. Rode `\(commandName) keep-profile on` de novo.")
        }
        LoginAgent.recentLog(lines: 10).forEach { print("  \($0)") }
    }
default:
    usage()
    exit(1)
}
