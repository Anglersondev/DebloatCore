import Charts
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct MemoryView: View {
    @Environment(AppModel.self) var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LeaksCard()
                OpenAppsCard()
                if let m = model.memory {
                    Card(title: L("Composição da memória", "Memory breakdown"), symbol: "memorychip") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], alignment: .leading, spacing: 12) {
                            Metric(label: L("Física", "Physical"), value: formatBytes(m.physical))
                            Metric(label: L("Usada", "Used"), value: formatBytes(m.used))
                            Metric(label: L("Apps", "Apps"), value: formatBytes(m.appMemory))
                            Metric(label: "Wired", value: formatBytes(m.wired))
                            Metric(label: L("Comprimida", "Compressed"), value: formatBytes(m.compressed))
                            Metric(label: L("Cache de arquivos", "Cached files"), value: formatBytes(m.fileBacked))
                            Metric(label: L("Recuperável", "Reclaimable"), value: formatBytes(m.reclaimable))
                            Metric(label: L("Livre", "Free"), value: formatBytes(m.free))
                            if let used = m.swapUsed, let total = m.swapTotal {
                                Metric(label: "Swap", value: "\(formatBytes(used)) / \(formatBytes(total))")
                            } else { Metric(label: "Swap", value: L("Indisponível", "Unavailable")) }
                            if let r = m.compressionRatio { Metric(label: L("Compressão", "Compression"), value: String(format: "%.1fx", r)) }
                        }
                        Text(L("Cache de arquivos é memória que o macOS devolve na hora quando precisa; RAM \"cheia\" de cache não é problema. O que indica falta de memória é pressão elevada, swap crescendo e muita compressão.",
                               "Cached files are memory macOS hands back instantly when needed; RAM \"full\" of cache isn't a problem. Signs of memory shortage are elevated pressure, growing swap and heavy compression."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if model.memoryHistory.samples.count > 2 {
                        Card(title: L("Histórico recente", "Recent history"), symbol: "chart.xyaxis.line") {
                            Chart(model.memoryHistory.samples, id: \.date) { s in
                                LineMark(x: .value(L("Hora", "Time"), s.date), y: .value(L("Usada (GB)", "Used (GB)"), Double(s.used) / 1_073_741_824))
                                    .foregroundStyle(by: .value("Série", L("Usada", "Used")))
                                if let swap = s.swapUsed {
                                    LineMark(x: .value(L("Hora", "Time"), s.date), y: .value("Swap (GB)", Double(swap) / 1_073_741_824))
                                        .foregroundStyle(by: .value("Série", "Swap"))
                                }
                            }
                            .frame(height: 180)
                            if let g = model.memoryHistory.swapGrowthPerMinute {
                                Text(String(format: L("Variação do swap: %+.0f MB/min", "Swap change: %+.0f MB/min"), g / 1_048_576))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    Text(model.sampled ? L("Memória indisponível", "Memory unavailable") : L("Lendo memória…", "Reading memory…"))
                        .foregroundStyle(.secondary)
                }
                Card(title: L("Memória por aplicativo", "Memory by app"), symbol: "square.grid.2x2") {
                    Text(L("Footprint agrupado por app, incluindo processos auxiliares. Processos de outros usuários e protegidos podem não informar valores.",
                           "Footprint grouped by app, including helper processes. Processes of other users and protected ones may not report values."))
                        .font(.caption).foregroundStyle(.secondary)
                    Table(Array(model.groups.prefix(40))) {
                        TableColumn(L("App", "App")) { g in Text(g.name) }
                        TableColumn(L("Footprint medido", "Measured footprint")) { g in
                            Text(g.footprint.map { formatBytes($0) } ?? "—").monospacedDigit()
                        }
                            .width(100)
                        TableColumn(L("Processos", "Processes")) { g in Text("\(g.processes.count)").monospacedDigit() }
                            .width(80)
                    }
                    .frame(minHeight: 320)
                }
            }
            .padding(20)
        }
    }
}

struct CPUView: View {
    @Environment(AppModel.self) var model

    struct TopRow: Identifiable {
        var id: Int32 { process.pid }
        let process: ProcessSample
        let cpu: Double
    }

    var topProcesses: [TopRow] {
        Array(model.processes.compactMap { p in model.processCPU[p.pid].map { TopRow(process: p, cpu: $0) } }
            .sorted { $0.cpu > $1.cpu }.prefix(25))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Núcleos", "Cores"), symbol: "cpu") {
                    if let p = model.info.performanceCores, let e = model.info.efficiencyCores {
                        Text(L("\(p) núcleos de desempenho e \(e) de eficiência. O macOS decide em qual núcleo cada tarefa roda; apps não escolhem núcleos diretamente.",
                               "\(p) performance and \(e) efficiency cores. macOS decides which core runs each task; apps can't pick cores directly."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let c = model.cpu {
                        HStack(alignment: .bottom, spacing: 3) {
                            ForEach(Array(c.perCore.enumerated()), id: \.offset) { i, v in
                                VStack {
                                    RoundedRectangle(cornerRadius: 2).fill(Color.accentColor)
                                        .frame(width: 14, height: max(2, 80 * v))
                                    Text("\(i)").font(.system(size: 8)).foregroundStyle(.secondary)
                                }
                                .accessibilityLabel(L("Núcleo \(i): \(Int(v * 100))%", "Core \(i): \(Int(v * 100))%"))
                            }
                        }
                        .frame(height: 100, alignment: .bottom)
                    } else { LoadingOrEmpty(text: L("Medindo…", "Measuring…")) }
                }
                Card(title: L("Processos com mais CPU", "Top CPU processes"), symbol: "list.number") {
                    if topProcesses.isEmpty {
                        LoadingOrEmpty(text: L("Aguardando a segunda amostra…", "Waiting for the second sample…"))
                    }
                    ForEach(topProcesses) { row in
                        let p = row.process
                        HStack {
                            Text(p.appName).lineLimit(1)
                            Text("pid \(p.pid)").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            if let t = p.threads { Text("\(t) threads").font(.caption).foregroundStyle(.secondary) }
                            Text(String(format: "%.1f%%", row.cpu)).monospacedDigit().frame(width: 70, alignment: .trailing)
                        }
                    }
                }
            }
            .padding(20)
        }
    }
}

struct StorageView: View {
    private enum Page: Hashable { case cleanup, files, apps, disk }

    @Environment(AppModel.self) var model
    @ViewState private var page = Page.cleanup
    @ViewState private var snapshots: [String]?
    @ViewState private var queriedSnapshots = false
    @ViewState private var readingSnapshots = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Picker(L("Ferramentas de armazenamento", "Storage tools"), selection: $page) {
                    Text(L("Limpeza", "Cleanup")).tag(Page.cleanup)
                    Text(L("Arquivos", "Files")).tag(Page.files)
                    Text(L("Apps e sobras", "Apps and leftovers")).tag(Page.apps)
                    Text(L("Disco", "Disk")).tag(Page.disk)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                switch page {
                case .cleanup:
                    CleanupView()
                    TrashCard()
                case .files:
                    LargeFilesCard()
                    DiskAnalyzerCard()
                case .apps:
                    OptionalAppleContentCard()
                    OrphansCard()
                case .disk:
                    diskCards
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder private var diskCards: some View {
        Card(title: L("Disco de inicialização", "Startup disk"), symbol: "internaldrive") {
            if let root = model.volumes.first(where: \.isRoot) {
                LabeledContent(L("Volume", "Volume"), value: root.name)
                if let available = root.available {
                    let used = max(0, root.total - available)
                    ProgressView(value: min(Double(used), Double(root.total)), total: Double(max(root.total, 1))) {
                        Text(L("Ocupação", "Space use"))
                    }
                    HStack(spacing: 28) {
                        Metric(label: L("Disponível agora", "Available now"), value: formatFileSize(available))
                        Metric(label: L("Capacidade", "Capacity"), value: formatFileSize(root.total))
                    }
                }
                if let important = root.availableForImportantUsage, important != root.available {
                    Text(L("Estimativa do macOS para uso importante: \(formatFileSize(important)).",
                           "macOS estimate for important usage: \(formatFileSize(important))."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(L("Não foi possível ler o disco de inicialização.", "Startup disk information is unavailable."))
                    .foregroundStyle(.secondary)
            }
            Button(L("Atualizar volumes", "Refresh volumes")) { model.refreshAll() }
        }
        let otherVolumes = model.volumes.filter { !$0.isRoot }
        if !otherVolumes.isEmpty {
            Card(title: L("Outros volumes", "Other volumes"), symbol: "externaldrive") {
                ForEach(otherVolumes) { v in volume(v) }
            }
        }
        Card(title: L("Snapshots locais do Time Machine", "Local Time Machine snapshots"), symbol: "clock.arrow.circlepath") {
            if let snapshots, !snapshots.isEmpty {
                ForEach(snapshots, id: \.self) { Text($0).font(.caption.monospaced()).textSelection(.enabled) }
            } else if queriedSnapshots {
                Text(snapshots == nil ? L("Leitura dos snapshots indisponível.", "Snapshot query unavailable.") :
                     L("Nenhum snapshot local informado.", "No local snapshots reported."))
                    .foregroundStyle(.secondary)
            }
            Button(L("Consultar snapshots", "Check snapshots")) { Task { await readSnapshots() } }
                .disabled(readingSnapshots)
        }
    }

    private func volume(_ v: VolumeInfo) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(v.name).fontWeight(.semibold)
                if let available = v.available {
                    ProgressView(value: Double(max(0, v.total - available)), total: Double(max(v.total, 1)))
                    Text(L("\(formatFileSize(available)) livres de \(formatFileSize(v.total))", "\(formatFileSize(available)) free of \(formatFileSize(v.total))"))
                        .font(.caption).foregroundStyle(.secondary)
                    if let important = v.availableForImportantUsage, important > available {
                        Text(L("Espaço estimado pelo macOS para uso importante: \(formatFileSize(important)).",
                               "macOS estimates \(formatFileSize(important)) available for important use."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text(L("Espaço disponível desconhecido", "Available space unknown")).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
    }

    @MainActor
    private func readSnapshots() async {
        readingSnapshots = true
        snapshots = await Task.detached(priority: .utility) { StorageProbe.localSnapshots() }.value
        queriedSnapshots = true
        readingSnapshots = false
    }
}

struct EnergyView: View {
    @Environment(AppModel.self) var model
    @ViewState private var assertions: [String]?
    @ViewState private var assertionReadFinished = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Bateria e energia", "Battery and power"), symbol: "battery.75percent") {
                    if let p = model.power {
                        if p.hasBattery == true {
                            HStack(spacing: 18) {
                                if let pct = p.percentage { Metric(label: L("Carga", "Charge"), value: "\(pct)%") }
                                if let c = p.cycleCount { Metric(label: L("Ciclos", "Cycles"), value: "\(c)") }
                                if let h = p.healthPercent { Metric(label: L("Capacidade", "Capacity"), value: "\(h)%") }
                            }
                            if let cond = p.condition { Text(L("Condição: \(cond)", "Condition: \(cond)")).font(.caption) }
                        } else if p.hasBattery == false {
                            Text(L("Sem bateria interna detectada.", "No internal battery detected."))
                        } else {
                            Text(L("Dados da bateria indisponíveis.", "Battery data unavailable."))
                        }
                        Text(L("Modo de Pouca Energia: \(p.lowPowerMode ? "ligado" : "desligado") · Temperatura: \(ThermalStateText(raw: p.thermalState).text)",
                               "Low Power Mode: \(p.lowPowerMode ? "on" : "off") · Temperature: \(ThermalStateText(raw: p.thermalState).text)"))
                            .font(.caption).foregroundStyle(.secondary)
                    } else { LoadingOrEmpty(text: L("Lendo…", "Reading…")) }
                }
                Card(title: L("Apps impedindo o repouso", "Apps preventing sleep"), symbol: "moon.zzz") {
                    if let assertions {
                        if assertions.isEmpty {
                            Text(L("Nenhuma asserção de repouso ativa encontrada.", "No active sleep assertions found.")).foregroundStyle(.secondary)
                        }
                        ForEach(assertions, id: \.self) { Text($0).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }
                    } else if assertionReadFinished {
                        Text(L("Não foi possível ler as asserções.", "Could not read sleep assertions.")).foregroundStyle(.secondary)
                    }
                    Button(L("Verificar asserções", "Check assertions")) { Task { await load() } }.buttonStyle(.link)
                }
                SleepSettingsCard()
                Text(L("O DebloatCore nunca altera proteções térmicas, da bateria ou de energia.",
                       "DebloatCore never changes thermal, battery or power protections."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .task { await load() }
    }

    @MainActor
    func load() async {
        let result = await Task.detached(priority: .utility) { PowerProbe.sleepPreventingAssertions() }.value
        guard !Task.isCancelled else { return }
        assertions = result
        assertionReadFinished = true
    }
}

struct PrivacyView: View {
    @Environment(AppModel.self) var model

    func row(_ title: String, _ state: ProtectionState?, _ explanation: String) -> some View {
        HStack(alignment: .top) {
            Image(systemName: state == .enabled ? "checkmark.shield.fill" : state == .disabled ? "exclamationmark.shield" : "questionmark.circle")
                .foregroundStyle(state == .enabled ? .green : state == .disabled ? .orange : .secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text("\(title): \(state == .enabled ? L("ligado", "on") : state == .disabled ? L("desligado", "off") : L("desconhecido", "unknown"))")
                    .fontWeight(.semibold)
                Text(explanation).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Proteções do sistema", "System protections"), symbol: "lock.shield") {
                    row(L("Proteção da Integridade do Sistema (SIP)", "System Integrity Protection (SIP)"), model.security?.sip,
                        L("Impede alterações em arquivos e processos do sistema. O DebloatCore não pede para desligar.",
                          "Prevents changes to system files and processes. DebloatCore never asks you to turn it off."))
                    row("FileVault", model.security?.fileVault,
                        L("Criptografa o disco. Recomendado ligado.", "Encrypts the disk. Recommended on."))
                    row("Gatekeeper", model.security?.gatekeeper,
                        L("Verifica a origem dos apps antes de abrir.", "Checks where apps come from before opening them."))
                }
                Text(L("O DebloatCore não desativa mecanismos de segurança, não mexe no banco de permissões (TCC) e não coleta senhas, tokens ou cookies. Telemetria própria: nenhuma.",
                       "DebloatCore doesn't disable security mechanisms, doesn't touch the permissions database (TCC) and doesn't collect passwords, tokens or cookies. Own telemetry: none."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
    }
}
