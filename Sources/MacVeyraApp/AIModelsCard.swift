import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Modelos da Apple Intelligence já baixados e a remoção deles (EXPERIMENTAL; ideia do RemoveMacAI/pared, MIT).
struct AIModelsCard: View {
    @Environment(AppModel.self) private var model
    let disabledFeatures: Set<String>
    @ViewState private var status: [AIModelStore.Status] = []
    @ViewState private var selected = Set<String>()
    @ViewState private var loading = true
    @ViewState private var working = false
    @ViewState private var confirm = false
    @ViewState private var message: String?

    private var total: Int64 { status.filter { selected.contains($0.id) }.compactMap(\.bytes).reduce(0, +) }

    private var unusedDownloadedSets: Set<String> {
        let catalog = model.catalog
        let kept = Set(catalog.aiFeatures.map(\.id)).subtracting(disabledFeatures)
        let removable = Set(catalog.modelSetsRemovable(keeping: kept, on: model.info.macOS).map(\.id))
        return Set(status.filter { removable.contains($0.id) && $0.isPresent == true }.map(\.id))
    }

    var body: some View {
        Card(title: L("Modelos de IA baixados", "Downloaded AI models"), symbol: "externaldrive.badge.minus") {
            Text(L("A remoção é experimental. Um pedido aceito pelo macOS pode levar tempo para liberar espaço. Recursos ativos podem baixar os modelos novamente.",
                   "Model removal is experimental. After macOS accepts a request, it can take time for space to free up. Active features may download their models again."))
                .font(.callout).foregroundStyle(.secondary)
            if loading {
                ProgressView().controlSize(.small)
            } else if !AIModelStore.isAvailable {
                Text(L("Indisponível nesta versão do macOS.", "Unavailable on this macOS version.")).foregroundStyle(.secondary)
            } else {
                ForEach(status) { s in
                    Toggle(isOn: Binding(get: { selected.contains(s.id) }, set: { if $0 { selected.insert(s.id) } else { selected.remove(s.id) } })) {
                        HStack {
                            Text(s.modelSet.title.localized)
                            Spacer()
                            Text(sizeText(s))
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .disabled(s.isPresent != true || working)
                }
                Button(L("Selecionar modelos dispensados pelo perfil", "Select sets unused by the draft")) {
                    selected = unusedDownloadedSets
                }
                .disabled(unusedDownloadedSets.isEmpty || working)
                Text(L("A seleção pelo rascunho preserva os conjuntos usados pelos recursos que você deixou ligados. Confira se o perfil está instalado antes de apagar.",
                       "Selection from the draft keeps sets used by features you left on. Check that the profile is installed before removing models."))
                    .font(.caption).foregroundStyle(.secondary)
                if selected.contains("foundation") {
                    Label(L("Outros apps que usam o modelo da Apple no próprio Mac também perdem esse recurso até ele ser baixado de novo.",
                            "Other apps that use Apple's on-device model also lose that feature until it is downloaded again."),
                          systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                }
                HStack {
                    Button(total > 0 ? L("Apagar \(formatFileSize(total))", "Remove \(formatFileSize(total))") : L("Apagar", "Remove"), role: .destructive) { confirm = true }
                        .buttonStyle(.borderedProminent).tint(.red)
                        .disabled(selected.isEmpty || working)
                    if working { ProgressView().controlSize(.small) }
                }
            }
            if let message { Text(message).font(.caption) }
        }
        .task { await reload() }
        .confirmationDialog(L("Apagar os modelos escolhidos?", "Remove the selected models?"), isPresented: $confirm) {
            Button(L("Apagar", "Remove"), role: .destructive) { remove() }
        } message: {
            Text(L("Os recursos que usam esses modelos param de funcionar até o macOS baixá-los de novo. O espaço aparece livre aos poucos.",
                   "Features that use these models stop working until macOS downloads them again. The space frees up gradually."))
        }
    }

    private func sizeText(_ s: AIModelStore.Status) -> String {
        switch s.isPresent {
        case true?: return s.bytes.map { formatFileSize($0) } ?? L("baixado, tamanho não informado", "downloaded, size unknown")
        case false?: return L("não baixado", "not downloaded")
        case nil: return L("não informado", "unknown")
        }
    }

    private func reload() async {
        let catalog = model.catalog
        let result = await Task.detached(priority: .utility) { AIModelStore.status(catalog) }.value
        guard !Task.isCancelled else { return }
        status = result
        selected = selected.filter { id in result.contains { $0.id == id && $0.isPresent == true } }
        loading = false
    }

    private func remove() {
        let sets = status.filter { selected.contains($0.id) }.map(\.modelSet)
        working = true
        Task {
            let outcome = await Task.detached(priority: .userInitiated) {
                Result { try AIModelStore.remove(sets) }
            }.value
            switch outcome {
            case .success(0):
                message = L("Nenhum modelo baixado nos conjuntos escolhidos.", "No downloaded models in the selected sets.")
            case .success(let count):
                message = L("Pedidos aceitos: \(count). Confira abaixo o espaço ainda ocupado.",
                            "Requests accepted: \(count). Check the remaining model sizes below.")
            case .failure(let error):
                message = error.localizedDescription
            }
            selected = []
            await reload()
            working = false
        }
    }
}
