import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct PersistenceView: View {
    @ViewState private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text(L("Iniciam sozinhos", "Start on their own")).tag(0)
                Text(L("Extensões", "Extensions")).tag(1)
                Text(L("Outros", "Other")).tag(2)
                Text(L("Todos os serviços", "All services")).tag(3)
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 560).padding(.top, 12)
            switch tab {
            case 0: BackgroundItemsTab()
            case 1: ExtensionsTab()
            case 2: OtherStartupTab()
            default: LaunchdInventoryView()
            }
        }
    }
}

struct LaunchdInventoryView: View {
    @ViewState private var report: PersistenceReport?
    @ViewState private var search = ""
    @ViewState private var showSystem = false
    @ViewState private var revision = 0
    @ViewState private var selected: LaunchdItem?

    private var visibleItems: [LaunchdItem] {
        (report?.items ?? []).filter {
            (showSystem || !$0.usesSystemDirectory) &&
                (search.isEmpty || $0.manifest.label.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Toggle(L("Incluir diretórios do sistema", "Include system directories"), isOn: $showSystem)
                Spacer()
                Button(L("Atualizar inventário", "Refresh inventory")) { revision += 1 }.disabled(report == nil)
            }
            if let report {
                Text(L("Arquivos launchd encontrados no disco. A presença de um plist não informa se o serviço está em execução.",
                       "Launchd files found on disk. A plist does not indicate whether its job is running."))
                    .font(.caption).foregroundStyle(.secondary)
                if report.directoriesUnavailable > 0 {
                    Text(L("Diretórios indisponíveis: \(report.directoriesUnavailable)",
                           "Unavailable directories: \(report.directoriesUnavailable)"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if visibleItems.isEmpty {
                    ContentUnavailableView(L("Nenhum arquivo corresponde à seleção", "No files match the selection"),
                                           systemImage: "list.bullet")
                } else {
                    List(visibleItems) { item in
                        Button {
                            selected = item
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.manifest.label)
                                    Text(item.path).lineLimit(1).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(item.domain.rawValue).font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                ProgressView(L("Lendo arquivos launchd…", "Reading launchd files…"))
            }
        }
        .padding()
        .searchable(text: $search, prompt: L("Buscar rótulo", "Search label"))
        .sheet(item: $selected) { item in PersistenceDetail(item: item) }
        .task(id: revision) {
            report = nil
            let result = await Task.detached(priority: .utility) { PersistenceProbe.inventory() }.value
            guard !Task.isCancelled else { return }
            report = result
        }
    }
}

private struct PersistenceDetail: View {
    let item: LaunchdItem
    @Environment(\.dismiss) private var dismiss
    @ViewState private var signature: CodeSignatureStatus?
    @ViewState private var reading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(item.manifest.label).font(.title2).textSelection(.enabled)
            Text(item.path).font(.caption).textSelection(.enabled)
            Text(L("Carrega na inicialização do domínio: ", "Loads at domain startup: ") +
                 (item.manifest.runAtLoad ? L("sim", "yes") : L("não declarado", "not declared")))
            Text(L("Manter em execução: ", "Keep running: ") + keepAlive)
            if let path = item.manifest.executable {
                Text(path).font(.caption).textSelection(.enabled)
                Button(L("Verificar assinatura", "Check signature")) {
                    reading = true
                    Task {
                        signature = await Task.detached(priority: .utility) { CodeSignatureProbe.read(executablePath: path) }.value
                        reading = false
                    }
                }
                .disabled(reading)
                if reading { ProgressView() }
            } else {
                Text(L("Caminho absoluto do executável não declarado.", "No absolute executable path declared."))
            }
            if let signature {
                Text(signatureText(signature.state))
                if let signer = signature.signer { Text(signer).font(.caption) }
                if let team = signature.teamIdentifier { Text("Team ID: \(team)").font(.caption) }
            }
            Button(L("Fechar", "Close")) { dismiss() }.keyboardShortcut(.cancelAction)
        }
        .padding(24)
        .frame(minWidth: 490)
    }

    private var keepAlive: String {
        switch item.manifest.keepAlive {
        case .always: return L("sim", "yes")
        case .conditional: return L("condicional", "conditional")
        case .absent: return L("não declarado ou falso", "false or not declared")
        }
    }

    private func signatureText(_ state: CodeSignatureStatus.State) -> String {
        switch state {
        case .valid: return L("Assinatura local válida", "Valid local signature")
        case .unsigned: return L("Assinatura ausente", "Unsigned")
        case .invalid: return L("Falha na verificação da assinatura", "Signature verification failed")
        case .unavailable: return L("Estado da assinatura indisponível", "Signature status unavailable")
        }
    }
}
