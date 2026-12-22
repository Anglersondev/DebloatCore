import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct SpotlightView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var volumes: [SpotlightIndex]?
    @ViewState private var finished = false
    @ViewState private var refresh = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Indexação por volume", "Indexing by volume"), symbol: "magnifyingglass") {
                    if let volumes, !volumes.isEmpty {
                        ForEach(volumes) { volume in
                            HStack {
                                Text(volume.path).textSelection(.enabled)
                                Spacer()
                                Text(status(volume.state)).foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Text(!finished ? L("Lendo indexação…", "Reading indexing status…") :
                                volumes == nil ? L("A leitura do Spotlight falhou.", "Could not read Spotlight status.") :
                                L("Nenhum volume com estado informado.", "No volumes reported their indexing status."))
                            .foregroundStyle(.secondary)
                    }
                    Button(L("Atualizar indexação", "Refresh indexing status")) { refresh += 1 }.disabled(!finished)
                }
                Card(title: L("Processos de indexação observados", "Observed indexing processes"), symbol: "list.bullet") {
                    let processes = model.processes.filter(SpotlightProbe.isWorker)
                    if processes.isEmpty {
                        Text(L("Nenhum processo identificável na última amostra.", "No identifiable processes in the latest sample."))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(processes) { process in
                        HStack {
                            Text("\(process.name) · PID \(process.pid)")
                            Spacer()
                            Text(process.footprintBytes.map { formatBytes($0) } ?? "—")
                            Text(model.processCPU[process.pid].map { String(format: "%.1f%% CPU", $0) } ?? "—")
                                .monospacedDigit()
                        }
                    }
                }
            }
            .padding(20)
        }
        .task(id: refresh) {
            finished = false
            let result = await Task.detached(priority: .utility) { SpotlightProbe.volumes() }.value
            guard !Task.isCancelled else { return }
            volumes = result
            finished = true
        }
    }

    private func status(_ state: SpotlightIndex.State) -> String {
        switch state {
        case .enabled: return L("Indexação habilitada", "Indexing enabled")
        case .disabled: return L("Indexação desabilitada", "Indexing disabled")
        case .unknown: return L("Estado desconhecido", "Unknown state")
        }
    }
}

struct GraphicsView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var displays: [DisplaySample]?
    @ViewState private var finished = false
    @ViewState private var refresh = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LiquidGlassCard()
                Card(title: "WindowServer", symbol: "macwindow") {
                    if let proc = GraphicsProbe.windowServer(in: model.processes) {
                        Text("PID \(proc.pid)")
                        HStack(spacing: 18) {
                            Metric(label: L("Memória residente", "Resident memory"),
                                   value: proc.residentBytes.map { formatBytes($0) } ?? "—")
                            Metric(label: "Footprint", value: proc.footprintBytes.map { formatBytes($0) } ?? "—")
                            Metric(label: "CPU", value: model.processCPU[proc.pid].map { String(format: "%.1f%%", $0) } ?? "—")
                        }
                    } else {
                        Text(L("O WindowServer não foi identificado na última amostra acessível.",
                               "WindowServer could not be identified in the latest accessible sample."))
                            .foregroundStyle(.secondary)
                    }
                }
                Card(title: L("Monitores ativos", "Active displays"), symbol: "display") {
                    if let displays, !displays.isEmpty {
                        ForEach(displays) { display in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(display.isBuiltIn ? L("Integrado", "Built-in") : L("Externo", "External"))
                                    .fontWeight(.medium)
                                if display.isMain { Text(L("Monitor principal", "Main display")).foregroundStyle(.secondary) }
                                if let w = display.logicalWidth, let h = display.logicalHeight {
                                    Text(L("Modo lógico: \(w) × \(h)", "Logical mode: \(w) × \(h)"))
                                }
                                if let w = display.pixelWidth, let h = display.pixelHeight {
                                    Text(L("Modo em pixels: \(w) × \(h)", "Pixel mode: \(w) × \(h)"))
                                }
                                Text(display.refreshRate.map {
                                    String(format: L("Taxa informada: %.1f Hz", "Reported rate: %.1f Hz"), $0)
                                } ?? L("Taxa não informada pelo modo", "Refresh rate unavailable for this mode"))
                            }
                        }
                    } else {
                        Text(!finished ? L("Lendo monitores…", "Reading displays…") :
                                displays == nil ? L("Leitura de monitores indisponível.", "Display query unavailable.") :
                                L("Nenhum monitor ativo informado.", "No active displays reported."))
                            .foregroundStyle(.secondary)
                    }
                    Button(L("Atualizar monitores", "Refresh displays")) { refresh += 1 }.disabled(!finished)
                }
            }
            .padding(20)
        }
        .task(id: refresh) {
            finished = false
            let result = await Task.detached(priority: .utility) { GraphicsProbe.displays() }.value
            guard !Task.isCancelled else { return }
            displays = result
            finished = true
        }
    }
}

struct NetworkView: View {
    @ViewState private var snapshot: LocalNetworkStatus?
    @ViewState private var refresh = 0
    @ViewState private var loading = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let snapshot {
                    Card(title: L("Configuração local", "Local configuration"), symbol: "network") {
                        Text(L("Interface IPv4 principal: ", "Primary IPv4 interface: ") + (snapshot.primaryIPv4Interface ?? "—"))
                        Text(L("Interface IPv6 principal: ", "Primary IPv6 interface: ") + (snapshot.primaryIPv6Interface ?? "—"))
                        Text(L("Servidores DNS na configuração global: ", "Servers in global DNS configuration: ")
                             + (snapshot.dnsServerCount.map(String.init) ?? "—"))
                        if let modes = snapshot.configuredProxyModes {
                            Text(L("Proxies configurados: ", "Configured proxies: ") + (modes.isEmpty ? L("nenhum", "none") : modes.joined(separator: ", ")))
                        } else { Text(L("Proxy indisponível", "Proxy status unavailable")) }
                    }
                    Card(title: L("Interfaces", "Interfaces"), symbol: "point.3.connected.trianglepath.dotted") {
                        if let interfaces = snapshot.interfaces, !interfaces.isEmpty {
                            ForEach(interfaces) { item in
                                HStack {
                                    Text(item.name).monospaced()
                                    if item.isLoopback { Text("loopback").foregroundStyle(.secondary) }
                                    Spacer()
                                    if item.hasIPv4 { Text("IPv4") }
                                    if item.hasIPv6 { Text("IPv6") }
                                    Text(item.isUp ? L("Habilitada", "Up") : L("Desabilitada", "Down"))
                                }
                            }
                        } else {
                            Text(snapshot.interfaces == nil ? L("Leitura de interfaces indisponível.", "Interface query unavailable.") :
                                 L("Nenhuma interface foi informada.", "No interfaces reported.")).foregroundStyle(.secondary)
                        }
                    }
                } else { LoadingOrEmpty(text: L("Lendo configuração de rede…", "Reading network configuration…")) }
                Button(L("Atualizar diagnóstico", "Refresh diagnostics")) { refresh += 1 }.disabled(loading)
            }
            .padding(20)
        }
        .task(id: refresh) {
            loading = true
            let result = await Task.detached(priority: .utility) { NetworkProbe.read() }.value
            guard !Task.isCancelled else { return }
            snapshot = result
            loading = false
        }
    }
}

/// Aparece quando os serviços que gravam relatórios de falha estão desligados, por este app ou por outro.
struct CrashReportsCard: View {
    @Environment(AppModel.self) private var model
    @ViewState private var planBox: PlanBox?

    private func isSystem(_ operation: SystemOperation) -> Bool {
        if case .enableService(_, .system) = operation { return true }
        return false
    }

    var body: some View {
        let user = model.crashServicesOff.filter { !isSystem($0) }
        let system = model.crashServicesOff.filter(isSystem)
        VStack(spacing: 0) {
            if !model.crashServicesOff.isEmpty {
                Card(title: L("Relatórios de falha desligados", "Crash reports are off"), symbol: "exclamationmark.triangle") {
                    Text(L("Sem estes serviços o macOS pode não registrar por que um app fechou ou o Mac travou. Vale ligar de novo se o Mac estiver reiniciando sozinho. A mudança vale depois de reiniciar.",
                           "Without these services macOS may not record why an app quit or the Mac froze. Turn them back on if your Mac restarts by itself. The change takes effect after a restart."))
                        .font(.callout).foregroundStyle(.secondary)
                    ForEach(user + system, id: \.self) { operation in
                        Text("• " + (model.catalog.summary(of: operation)?.localized ?? operation.subjectKey)).font(.callout)
                    }
                    if !user.isEmpty {
                        Button(L("Ligar de novo…", "Turn back on…")) {
                            Task {
                                planBox = PlanBox(plan: await model.plan(user, title: L("Ligar relatórios de falha", "Turn crash reports on")))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isBusy)
                    }
                    if !system.isEmpty {
                        let commands = system.map { "sudo " + $0.displayCommand }.joined(separator: "\n")
                        Text(L("Estes são do sistema e pedem senha de administrador. O DebloatCore não roda: copie e cole no Terminal.",
                               "These belong to the system and need an administrator password. DebloatCore doesn't run them: copy and paste into Terminal."))
                            .font(.caption).foregroundStyle(.secondary)
                        HStack(alignment: .top) {
                            Text(commands).font(.caption.monospaced()).textSelection(.enabled)
                            Button(L("Copiar", "Copy")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(commands, forType: .string)
                            }.controlSize(.small)
                        }
                    }
                }
            }
        }
        .sheet(item: $planBox) { box in PlanPreview(plan: box.plan) { model.apply(box.plan) } }
    }
}

struct SystemHealthView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var summary: IncidentSummary?
    @ViewState private var refresh = 0
    @ViewState private var loading = true
    @ViewState private var exportError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                CrashReportsCard()
                MaintenanceCard()
                Card(title: L("Sinais atuais", "Current signals"), symbol: "waveform.path") {
                    let unavailable = L("Indisponível", "Unavailable")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), alignment: .leading)], alignment: .leading) {
                        Metric(label: L("Pressão de memória", "Memory pressure"),
                               value: model.memory.map { MemoryPressureLevelText(raw: $0.pressure.rawValue).text } ?? unavailable)
                        Metric(label: L("Temperatura", "Temperature"),
                               value: model.power.map { ThermalStateText(raw: $0.thermalState).text } ?? unavailable)
                        Metric(label: L("Espaço livre", "Free space"),
                               value: model.volumes.first(where: \.isRoot)?.available.map { formatFileSize($0) } ?? unavailable)
                    }
                }
                Card(title: L("Relatórios dos últimos sete dias", "Reports from the last seven days"), symbol: "waveform.path.ecg") {
                    if let summary {
                        if summary.locationsRead == 0 {
                            Text(L("Pastas de diagnóstico indisponíveis.", "Diagnostic report folders unavailable."))
                        } else if summary.groups.isEmpty {
                            Text(L("Nenhum relatório recente nas pastas acessíveis.", "No recent reports in accessible folders."))
                        } else {
                            Metric(label: L("Relatórios detectados", "Reports found"),
                                   value: summary.groups.reduce(0) { $0 + $1.count }.formatted())
                        }
                        ForEach(summary.groups) { group in
                            HStack {
                                Text(title(group.kind))
                                Spacer()
                                Text("\(group.count)").monospacedDigit()
                                Text(group.newest.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                            }
                        }
                        if summary.locationsUnavailable > 0 {
                            Text(L("Pastas indisponíveis: \(summary.locationsUnavailable)", "Unavailable folders: \(summary.locationsUnavailable)"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text(L("A contagem usa metadados dos arquivos. O conteúdo e as causas dos incidentes dependem de análise adicional.",
                               "Counts use report file metadata. Report contents and causes require further analysis."))
                            .font(.caption).foregroundStyle(.secondary)
                        Button(L("Exportar resumo JSON…", "Export JSON summary…")) { export(summary) }
                            .disabled(summary.locationsRead == 0 || loading)
                    } else { LoadingOrEmpty(text: L("Lendo relatórios…", "Reading reports…")) }
                    if let exportError { Text(exportError).foregroundStyle(.red) }
                    Button(L("Atualizar relatórios", "Refresh reports")) { refresh += 1 }.disabled(loading)
                }
            }
            .padding(20)
        }
        .task(id: refresh) {
            loading = true
            let result = await Task.detached(priority: .utility) { HealthProbe.recentReports() }.value
            guard !Task.isCancelled else { return }
            summary = result
            loading = false
        }
    }

    private func title(_ kind: IncidentSummary.Kind) -> String {
        switch kind {
        case .crash: return L("Falhas de aplicativos (.crash)", "Application crashes (.crash)")
        case .possiblePanic: return L("Possíveis kernel panics", "Possible kernel panics")
        case .unresponsive: return L("Travamentos", "Unresponsive processes")
        case .ipsReport: return L("Outros relatórios .ips", "Other .ips reports")
        }
    }

    @MainActor
    private func export(_ summary: IncidentSummary) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "DebloatCore-saude.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(summary).write(to: url, options: .atomic)
            exportError = nil
        } catch { exportError = error.localizedDescription }
    }
}
