import AppKit
import MacVeyraCore
import SwiftUI
import UniformTypeIdentifiers

struct DebloatView: View {
    @EnvironmentObject var model: AppModel
    @State private var category: String? = "all"
    @State private var search = ""
    @State private var selected = Set<String>()
    @State private var onlyActive = false
    @State private var planBox: PlanBox?
    @State private var planning = false

    var filtered: [ServiceEntry] {
        model.catalog.services.filter { s in
            (category == nil || category == "all" || s.category == category)
                && (search.isEmpty || s.label.localizedCaseInsensitiveContains(search))
                && (!onlyActive || model.serviceStates[s.label] == .active)
        }
    }

    func stateText(_ s: AppModel.ServiceState?) -> String {
        switch s {
        case .active: return L("Habilitado", "Enabled")
        case .disabled: return L("Desativado", "Disabled")
        case .mixed: return L("Misto", "Mixed")
        case .absent: return L("Não existe neste macOS", "Not on this macOS")
        case .unknown: return L("Desconhecido", "Unknown")
        case nil: return "…"
        }
    }

    var body: some View {
        HSplitView {
            List(selection: $category) {
                Text(L("Todas as categorias", "All categories")).tag("all")
                ForEach(model.catalog.serviceCategories) { c in
                    Label(c.title.localized, systemImage: c.symbol).tag(c.id)
                }
            }
            .frame(minWidth: 220, maxWidth: 280)

            VStack(alignment: .leading, spacing: 8) {
                if let c = category.flatMap(model.catalog.serviceCategory(id:)) {
                    Text(c.summary.localized).font(.callout).foregroundStyle(.secondary)
                } else {
                    Text(L("\(model.catalog.services.count) serviços do catálogo. Serviços de segurança, energia, atualização e login nunca aparecem aqui. Com o SIP ligado, itens marcados \"SIP\" são reativados pelo macOS e ficam bloqueados.",
                           "\(model.catalog.services.count) catalog services. Security, power, update and login services never appear here. With SIP on, items marked \"SIP\" are re-enabled by macOS and stay blocked."))
                        .font(.callout).foregroundStyle(.secondary)
                }
                HStack {
                    Toggle(L("Somente habilitados", "Enabled only"), isOn: $onlyActive)
                    Spacer()
                    Button(L("Selecionar visíveis", "Select visible")) {
                        selected.formUnion(filtered.filter { $0.risk != .critical }.map(\.id))
                    }
                    Button(L("Limpar seleção", "Clear selection")) { selected.removeAll() }
                    Button(L("Simular \(selected.count)", "Simulate \(selected.count)")) {
                        let labels = model.catalog.services.filter { selected.contains($0.id) }.map(\.label)
                        planning = true
                        Task {
                            let title = L("Desativar serviços selecionados", "Disable selected services")
                            planBox = PlanBox(plan: await model.plan(disablingServices: labels, title: title))
                            planning = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(selected.isEmpty || model.isBusy || planning)
                }
                Table(filtered, selection: $selected) {
                    TableColumn(L("Serviço", "Service")) { s in
                        Text(s.shortName).help(s.label)
                    }
                    TableColumn(L("Categoria", "Category")) { s in
                        Text(model.catalog.serviceCategory(id: s.category)?.title.localized ?? s.category).foregroundStyle(.secondary)
                    }
                    TableColumn(L("Risco", "Risk")) { s in RiskBadge(risk: s.risk) }.width(80)
                    TableColumn("SIP") { s in
                        if s.requiresSIPDisabled { Image(systemName: "lock.fill").help(L("O macOS reativa com o SIP ligado", "macOS re-enables it with SIP on")) }
                    }.width(36)
                    TableColumn(L("Estado", "State")) { s in Text(stateText(model.serviceStates[s.label])) }.width(150)
                }
            }
            .padding(12)
        }
        .searchable(text: $search, prompt: L("Buscar serviço", "Search service"))
        .sheet(item: $planBox) { box in PlanPreview(plan: box.plan) { model.apply(box.plan) } }
    }
}

/// Apple Intelligence Remover + MobileConfig Studio (seção 10).
struct AIView: View {
    @EnvironmentObject var model: AppModel
    @State private var disabled = Set<String>()
    @State private var tweaks = Set<String>()
    @State private var name = "MacVeyra"
    @State private var slug = "ai-off"
    @State private var blockDownloads = false
    @State private var output: MobileConfigOutput?
    @State private var generatedRequest: MobileConfigRequest?
    @State private var error: String?
    @State private var showXML = false

    var builder: MobileConfigBuilder { MobileConfigBuilder(catalog: model.catalog, macOS: model.info.macOS) }
    var request: MobileConfigRequest {
        MobileConfigRequest(displayName: name, slug: slug, disabledAIFeatures: disabled,
                            tweaks: tweaks, blockModelDownloads: blockDownloads)
    }
    var currentOutput: MobileConfigOutput? { generatedRequest == request ? output : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Escolha o que desligar. O MacVeyra gera um perfil de configuração (.mobileconfig) localmente; nada é enviado para fora do Mac. Remover o perfil desfaz tudo.",
                       "Choose what to turn off. MacVeyra builds a configuration profile (.mobileconfig) locally; nothing leaves your Mac. Removing the profile undoes everything."))
                    .foregroundStyle(.secondary)
                Card(title: "Apple Intelligence", symbol: "sparkles") {
                    HStack {
                        Button(L("Selecionar tudo", "Select all")) {
                            disabled = Set(model.catalog.aiFeatures.filter { $0.isAvailable(on: model.info.macOS) }.map(\.id))
                        }
                        Button(L("Desmarcar tudo", "Deselect all")) { disabled.removeAll() }
                    }
                    ForEach(model.catalog.aiFeatures) { f in
                        let available = f.isAvailable(on: model.info.macOS)
                        Toggle(isOn: Binding(get: { disabled.contains(f.id) },
                                             set: { if $0 { disabled.insert(f.id) } else { disabled.remove(f.id) } })) {
                            VStack(alignment: .leading) {
                                Text(L("Desligar \(f.title.localized)", "Turn off \(f.title.localized)"))
                                Text(available ? f.summary.localized : L("Requer macOS \(f.since.description)", "Requires macOS \(f.since.description)"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .disabled(!available)
                    }
                    Toggle(L("Bloquear novos downloads dos modelos removíveis (experimental)", "Block new downloads of removable models (experimental)"),
                           isOn: $blockDownloads)
                    Text(L("Usa uma preferência não documentada pela Apple. A exclusão física dos modelos é outra operação, não é reversível pelo perfil e ainda não está disponível nesta versão.",
                           "Uses a preference Apple doesn't document. Physically deleting models is a separate operation, isn't reversible through the profile and isn't available in this version yet."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Card(title: L("Privacidade e restrições do perfil", "Privacy and profile restrictions"), symbol: "hand.raised") {
                    ForEach(model.catalog.tweaks.filter { $0.changes.contains { $0.needsConfigurationProfile } }) { t in
                        Toggle(isOn: Binding(get: { tweaks.contains(t.id) },
                                             set: { if $0 { tweaks.insert(t.id) } else { tweaks.remove(t.id) } })) {
                            VStack(alignment: .leading) {
                                Text(t.title.localized)
                                Text(t.summary.localized).font(.caption).foregroundStyle(.secondary)
                                if let c = t.caveat { Text(c.localized).font(.caption).foregroundStyle(.orange) }
                            }
                        }
                    }
                }
                Card(title: "MobileConfig Studio", symbol: "doc.badge.gearshape") {
                    TextField(L("Nome do perfil", "Profile name"), text: $name)
                    TextField(L("Identificador (letras, números, ponto, hífen)", "Identifier (letters, numbers, dot, hyphen)"), text: $slug)
                    Text("\(AppIdentity.profileIdentifierPrefix).\(slug)").font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    HStack {
                        Button(L("Gerar e validar", "Build and validate")) { build() }.buttonStyle(.borderedProminent)
                        Button(L("Salvar .mobileconfig…", "Save .mobileconfig…")) { save() }.disabled(currentOutput == nil)
                        Toggle(L("Ver XML", "Show XML"), isOn: $showXML).disabled(currentOutput == nil)
                    }
                    if let error { Text(error).foregroundStyle(.red) }
                    if let o = currentOutput {
                        let issues = MobileConfigValidator.validate(o.data)
                        Text(issues.isEmpty ? L("Perfil válido.", "Profile is valid.") : issues.map(\.description).joined(separator: "\n"))
                            .font(.caption).foregroundStyle(issues.contains { $0.severity == .error } ? .red : .secondary)
                        Text(L("Restrições: \(o.restrictions.count) · Domínios de preferências forçadas: \(o.forcedPreferences.count)",
                               "Restrictions: \(o.restrictions.count) · Forced preference domains: \(o.forcedPreferences.count)")).font(.caption)
                        ForEach(o.summary, id: \.self) { Text("• \($0)").font(.caption) }
                        ForEach(o.warnings, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                        if showXML {
                            ScrollView { Text(o.xml).font(.system(size: 11, design: .monospaced)).textSelection(.enabled) }
                                .frame(height: 260)
                        }
                    }
                    DisclosureGroup(L("Como instalar e o que esperar", "How to install and what to expect")) {
                        Text(MobileConfigBuilder.installInstructions.localized).font(.caption)
                        ForEach(ProfileDeployment.allCases, id: \.self) { d in
                            Text("• \(d.title.localized)").font(.caption)
                        }
                        Text(L("Algumas restrições da Apple só têm efeito em Macs supervisionados ou gerenciados por MDM. O MacVeyra não promete efeito em instalação manual sem validação real.",
                               "Some Apple restrictions only apply on supervised or MDM-managed Macs. MacVeyra doesn't promise effect on manual install without real validation."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
        }
    }

    func build() {
        error = nil
        do {
            let result = try builder.build(request)
            let errors = MobileConfigValidator.validate(result.data).filter { $0.severity == .error }
            guard errors.isEmpty else {
                output = nil
                error = errors.map(\.description).joined(separator: "\n")
                return
            }
            output = result
            generatedRequest = request
        } catch {
            output = nil
            self.error = String(describing: error)
        }
    }

    func save() {
        guard let o = currentOutput else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(slug).mobileconfig"
        panel.allowedContentTypes = [UTType(filenameExtension: "mobileconfig") ?? .xml]
        if panel.runModal() == .OK, let url = panel.url {
            do { try o.data.write(to: url, options: .atomic) } catch { self.error = error.localizedDescription }
        }
    }
}
