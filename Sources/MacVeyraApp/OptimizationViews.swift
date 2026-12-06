import AppKit
import MacVeyraCore
import SwiftUI
import UniformTypeIdentifiers

struct DebloatView: View {
    @EnvironmentObject var model: AppModel
    @ViewState private var category: String? = "all"
    @ViewState private var search = ""
    @ViewState private var selected = Set<String>()
    @ViewState private var onlyActive = false
    @ViewState private var planBox: PlanBox?
    @ViewState private var planning = false

    var filtered: [ServiceEntry] {
        model.catalog.services.filter { s in
            (category == nil || category == "all" || s.category == category)
                && (search.isEmpty || s.label.localizedCaseInsensitiveContains(search))
                && (!onlyActive || model.serviceStates[s.label] == .active)
        }
    }

    var visibleSelectionIDs: [String] {
        filtered.filter { $0.risk != .critical }.map(\.id)
    }

    private var selectedServices: [ServiceEntry] {
        model.catalog.services.filter { selected.contains($0.id) }
    }

    private var sipWarning: (title: String, detail: String)? {
        if model.sipEnabled == false {
            return (
                L("Proteção do macOS desativada", "macOS protection is off"),
                L("O SIP está desativado neste Mac. Isso reduz a proteção de componentes do sistema. A prévia ainda verifica permissões e restauração.",
                  "SIP is off on this Mac. This weakens protection for system components. The preview still checks permissions and whether changes can be restored.")
            )
        }
        guard selectedServices.contains(where: \.requiresSIPDisabled) else { return nil }
        if model.sipEnabled == true {
            return (
                L("Serviços bloqueados pelo SIP", "Services blocked by SIP"),
                L("O SIP está ativo. Os serviços marcados com cadeado ficam bloqueados na prévia. A Proteção da Integridade do Sistema é administrada pelo macOS.",
                  "SIP is enabled. Services marked with a lock stay blocked in the preview. macOS manages System Integrity Protection.")
            )
        }
        return (
            L("Estado do SIP não confirmado", "SIP status is unconfirmed"),
            L("Os serviços marcados com cadeado ficam bloqueados enquanto a proteção não puder ser verificada.",
              "Services marked with a lock stay blocked while the protection status cannot be verified.")
        )
    }

    func stateText(_ s: AppModel.ServiceState?) -> String {
        switch s {
        case .active: return L("Habilitado", "Enabled")
        case .disabled: return L("Desativado", "Disabled")
        case .mixed: return L("Misto", "Mixed")
        case .absent: return L("Não existe neste macOS", "Not on this macOS")
        case .unknown: return L("Não confirmado", "Unconfirmed")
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
                    Text(L("\(model.catalog.services.count) serviços do catálogo.", "\(model.catalog.services.count) catalog services."))
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let sipWarning {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(sipWarning.title, systemImage: "exclamationmark.triangle.fill").font(.headline)
                        Text(sipWarning.detail).font(.callout)
                        Link(L("Sobre o SIP na Apple", "About SIP at Apple"),
                             destination: URL(string: "https://support.apple.com/102149")!)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                } else {
                    Label(L("O cadeado indica bloqueio enquanto o SIP estiver ativo.",
                            "A lock indicates a block while SIP is enabled."), systemImage: "lock.fill")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Text(L("A prévia verifica permissões e se o estado anterior pode ser restaurado, inclusive para serviços sem cadeado.",
                       "The preview checks permissions and whether the previous state can be restored, including for services without a lock."))
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Toggle(L("Somente habilitados", "Enabled only"), isOn: $onlyActive)
                    Spacer()
                }
                HStack {
                    Button(L("Selecionar visíveis", "Select visible")) {
                        selected.formUnion(visibleSelectionIDs)
                    }
                    .disabled(visibleSelectionIDs.isEmpty || planning)
                    Button(L("Limpar seleção", "Clear selection")) { selected.removeAll() }
                        .disabled(selected.isEmpty || planning)
                    Spacer()
                    Button(L("Revisar e aplicar (\(selected.count))", "Review and apply (\(selected.count))")) {
                        let labels = selectedServices.map(\.label)
                        planning = true
                        Task {
                            let title = L("Desativar serviços selecionados", "Disable selected services")
                            planBox = PlanBox(plan: await model.plan(disablingServices: labels, title: title))
                            planning = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .help(L("Abre a prévia para você conferir antes de aplicar.",
                            "Opens the preview for you to review before applying."))
                    .disabled(selected.isEmpty || model.isBusy || planning)
                }
                Table(filtered) {
                    TableColumn(L("Marcar", "Select")) { service in
                        let label = L("Marcar \(service.label)", "Select \(service.label)")
                        Toggle(label, isOn: Binding(
                            get: { selected.contains(service.id) },
                            set: { checked in
                                if checked { selected.insert(service.id) } else { selected.remove(service.id) }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.checkbox)
                        .accessibilityLabel(label)
                        .disabled(service.risk == .critical || planning)
                    }.width(44)
                    TableColumn(L("Serviço", "Service")) { s in
                        Text(s.shortName).help(s.label)
                    }
                    TableColumn(L("Categoria", "Category")) { s in
                        Text(model.catalog.serviceCategory(id: s.category)?.title.localized ?? s.category).foregroundStyle(.secondary)
                    }
                    TableColumn(L("Risco", "Risk")) { s in RiskBadge(risk: s.risk) }.width(80)
                    TableColumn("SIP") { s in
                        if s.requiresSIPDisabled {
                            let hint = L("Bloqueado com o SIP ativo", "Blocked while SIP is enabled")
                            Image(systemName: "lock.fill").help(hint).accessibilityLabel(hint)
                        }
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

/// Apple Intelligence profile controls + MobileConfig Studio (seção 10).
struct AIView: View {
    @EnvironmentObject var model: AppModel
    @ViewState private var disabled = Set<String>()
    @ViewState private var tweaks = Set<String>()
    @ViewState private var name = AppIdentity.name
    @ViewState private var slug = "ai-off"
    @ViewState private var blockDownloads = false
    @ViewState private var output: MobileConfigOutput?
    @ViewState private var generatedRequest: MobileConfigRequest?
    @ViewState private var error: String?
    @ViewState private var showXML = false

    var builder: MobileConfigBuilder { MobileConfigBuilder(catalog: model.catalog, macOS: model.info.macOS) }
    var request: MobileConfigRequest {
        MobileConfigRequest(displayName: name, slug: slug, disabledAIFeatures: disabled,
                            tweaks: tweaks, blockModelDownloads: blockDownloads)
    }
    var currentOutput: MobileConfigOutput? { generatedRequest == request ? output : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Selecione os recursos que deseja restringir. O DebloatCore gera um perfil (.mobileconfig) localmente. Ao remover o perfil, o macOS deixa de gerenciar as restrições que vieram dele.",
                       "Select the features you want to restrict. DebloatCore builds the .mobileconfig profile locally. Removing the profile lifts the restrictions it delivered."))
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
                    Toggle(L("Tentar bloquear novos downloads de modelos (experimental)", "Attempt to block new model downloads (experimental)"),
                           isOn: $blockDownloads)
                    Text(L("Usa uma preferência não documentada pela Apple. O efeito sobre downloads ainda precisa de validação por versão e build do macOS.",
                           "Uses an undocumented Apple preference. Its effect on downloads still needs validation by macOS version and build."))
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
                        Text(L("Algumas restrições da Apple só têm efeito em Macs supervisionados ou gerenciados por MDM. O DebloatCore não promete efeito em instalação manual sem validação real.",
                               "Some Apple restrictions only apply on supervised or MDM-managed Macs. DebloatCore doesn't promise effect on manual install without real validation."))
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
