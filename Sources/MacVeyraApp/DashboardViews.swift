import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(model.info.model) · \(model.info.chip) · macOS \(model.info.macOS.description) (\(model.info.build))")
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                    Card(title: L("Memória", "Memory"), symbol: "memorychip") {
                        if let m = model.memory {
                            let p = MemoryPressureLevelText(raw: m.pressure.rawValue)
                            HStack {
                                Circle().fill(p.color).frame(width: 10, height: 10).accessibilityHidden(true)
                                Text(L("Pressão: \(p.text)", "Pressure: \(p.text)"))
                            }
                            HStack(spacing: 18) {
                                Metric(label: L("Usada", "Used"), value: formatBytes(m.used))
                                Metric(label: "Swap", value: m.swapUsed.map { formatBytes($0) } ?? L("Indisponível", "Unavailable"))
                                Metric(label: L("Comprimida", "Compressed"), value: formatBytes(m.compressed))
                            }
                        } else {
                            Text(model.sampled ? L("Memória indisponível", "Memory unavailable") : L("Lendo memória…", "Reading memory…"))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Card(title: "CPU", symbol: "cpu") {
                        if let c = model.cpu {
                            Metric(label: L("Uso total", "Total usage"), value: String(format: "%.0f%%", c.total * 100))
                            Text(L("Carga média: ", "Load average: ") + c.loadAverage.map { String(format: "%.2f", $0) }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        } else { LoadingOrEmpty(text: L("Medindo…", "Measuring…")) }
                    }
                    Card(title: L("Armazenamento", "Storage"), symbol: "internaldrive") {
                        if let root = model.volumes.first(where: \.isRoot) {
                            Metric(label: L("Disponível", "Available"), value: (root.availableForImportantUsage ?? root.available)
                                .map { formatBytes($0) } ?? L("Indisponível", "Unavailable"))
                            Text(L("de \(formatBytes(root.total))", "of \(formatBytes(root.total))")).font(.caption).foregroundStyle(.secondary)
                        } else { LoadingOrEmpty(text: L("Lendo volumes…", "Reading volumes…")) }
                    }
                    Card(title: L("Energia", "Energy"), symbol: "battery.75percent") {
                        if let p = model.power {
                            if p.hasBattery == true, let pct = p.percentage {
                                Metric(label: L("Bateria", "Battery"), value: "\(pct)%")
                            } else if p.hasBattery == false {
                                Text(L("Sem bateria interna detectada", "No internal battery detected"))
                            } else {
                                Text(L("Nível da bateria indisponível", "Battery level unavailable"))
                            }
                            Text(L("Estado térmico: \(p.thermalState)", "Thermal state: \(p.thermalState)")).font(.caption).foregroundStyle(.secondary)
                        } else { LoadingOrEmpty(text: L("Lendo energia…", "Reading power…")) }
                    }
                    Card(title: L("Serviços opcionais", "Optional services"), symbol: "square.stack.3d.down.right") {
                        if model.serviceStates.isEmpty {
                            LoadingOrEmpty(text: L("Verificando catálogo…", "Checking catalog…"))
                        } else {
                            let active = model.catalog.services.filter { model.serviceStates[$0.label] == .active }.count
                            let disabled = model.catalog.services.filter { model.serviceStates[$0.label] == .disabled }.count
                            HStack(spacing: 18) {
                                Metric(label: L("Habilitados", "Enabled"), value: "\(active)")
                                Metric(label: L("Desativados", "Disabled"), value: "\(disabled)")
                            }
                            Button(L("Abrir Deep Debloat", "Open Deep Debloat")) { model.selection = .debloat }.buttonStyle(.link)
                        }
                    }
                    Card(title: L("Perfil e alterações", "Profile and changes"), symbol: "slider.horizontal.3") {
                        let name = model.profiles.first { $0.id == model.activeProfileID }?.name.localized ?? L("Nenhum aplicado", "None applied")
                        Text(L("Último perfil aplicado no domínio do usuário: \(name)", "Last profile applied in the user domain: \(name)"))
                        if let last = model.transactions.first {
                            Text(L("Última alteração: \(last.title)", "Last change: \(last.title)")).font(.caption).foregroundStyle(.secondary)
                        }
                        Button(L("Ver histórico", "View history")) { model.selection = .history }.buttonStyle(.link)
                    }
                }
                RecommendationsList()
            }
            .padding(20)
        }
    }
}

struct RecommendationsList: View {
    @Environment(AppModel.self) var model

    var body: some View {
        Card(title: L("Recomendações", "Recommendations"), symbol: "lightbulb") {
            if model.recommendations.isEmpty {
                Text(model.sampled
                     ? L("Nenhuma recomendação para os dados disponíveis.", "No recommendations for the available readings.")
                     : L("Aguardando a primeira leitura do Mac…", "Waiting for the first readings from your Mac…"))
                    .foregroundStyle(.secondary)
            }
            ForEach(model.recommendations) { r in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(r.title.localized).fontWeight(.semibold)
                        Spacer()
                        RiskBadge(risk: r.risk)
                    }
                    Text(r.detail.localized).font(.callout).foregroundStyle(.secondary)
                    switch r.action {
                    case .openModule(let id):
                        if let m = Module(rawValue: id) {
                            Button(L("Abrir \(m.title)", "Open \(m.title)")) { model.selection = m }.buttonStyle(.link)
                        }
                    case .suggestProfile(let id):
                        if let p = model.profiles.first(where: { $0.id == id }) {
                            Button(L("Ver perfil \(p.name.localized)", "See \(p.name.localized) profile")) { model.selection = .profiles }
                                .buttonStyle(.link)
                        }
                    case .none:
                        EmptyView()
                    }
                }
                .padding(.vertical, 4)
                Divider()
            }
        }
    }
}

struct DiagnosisView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Leituras atuais", "Current readings"), symbol: "waveform.path.ecg") {
                    let unavailable = model.sampled ? L("Indisponível", "Unavailable") : L("Lendo…", "Reading…")
                    let disk = model.volumes.first(where: \.isRoot)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .leading)], alignment: .leading) {
                        Metric(label: L("Pressão de memória", "Memory pressure"),
                               value: model.memory.map { MemoryPressureLevelText(raw: $0.pressure.rawValue).text } ?? unavailable)
                        Metric(label: L("Swap em uso", "Swap used"),
                               value: model.memory?.swapUsed.map { formatBytes($0) } ?? unavailable)
                        Metric(label: L("Espaço disponível", "Available storage"),
                               value: (disk?.availableForImportantUsage ?? disk?.available).map { formatBytes($0) } ?? unavailable)
                    }
                    Button(L("Atualizar leituras", "Refresh readings")) { model.refreshAll() }
                }
                RecommendationsList()
            }
            .padding(20)
        }
    }
}

/// Fluxo Analisar → Recomendar → Ver o que muda → Autorizar → Aplicar → Verificar (seção 24).
struct OptimizeView: View {
    @Environment(AppModel.self) var model
    @ViewState private var selectedProfile = "balanced"
    @ViewState private var planBox: PlanBox?
    @ViewState private var planning = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Perfil", "Profile"), symbol: "slider.horizontal.3") {
                    Picker(L("Perfil", "Profile"), selection: $selectedProfile) {
                        ForEach(model.profiles.filter { $0.id != "custom" }) { p in Text(p.name.localized).tag(p.id) }
                        Text(L("Padrão do sistema", "System defaults")).tag("system-defaults")
                    }
                    if selectedProfile == "system-defaults" {
                        Text(L("Restaure os ajustes registrados pelo DebloatCore ao estado anterior a cada alteração.",
                               "Restore changes recorded by DebloatCore to the state before each change."))
                            .font(.callout).foregroundStyle(.secondary)
                        Button(L("Abrir Histórico e restauração", "Open History and restore")) { model.selection = .history }
                            .buttonStyle(.borderedProminent)
                    } else if let p = model.profiles.first(where: { $0.id == selectedProfile }) {
                        Text(p.summary.localized).font(.callout).foregroundStyle(.secondary)
                        Button(L("Ver o que muda", "Preview changes")) {
                            planning = true
                            Task {
                                planBox = PlanBox(plan: await model.plan(for: p))
                                planning = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isBusy || planning)
                    }
                }
                RebootCheckCard()
                KeepProfileCard()
            }
            .padding(20)
        }
        .sheet(item: $planBox) { box in
            PlanPreview(plan: box.plan) { model.apply(box.plan) }
        }
    }
}

struct PlanBox: Identifiable {
    let id = UUID()
    let plan: OperationPlan
}
