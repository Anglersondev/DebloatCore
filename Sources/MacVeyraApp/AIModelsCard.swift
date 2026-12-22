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
        return Set(status.filter { removable.contains($0.id) && ($0.bytes ?? 0) > 0 }.map(\.id))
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
                            Text(s.bytes.map { $0 > 0 ? formatFileSize(UInt64($0)) : L("não baixado", "not downloaded") } ?? "—")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .disabled((s.bytes ?? 0) == 0 || working)
                }
                Button(L("Selecionar modelos dispensados pelo perfil", "Select sets unused by the draft")) {
                    selected = unusedDownloadedSets
                }
                .disabled(unusedDownloadedSets.isEmpty || working)
                Text(L("A seleção pelo rascunho preserva os conjuntos usados pelos recursos que você deixou ligados. Confira se o perfil está instalado antes de apagar.",
                       "Selection from the draft keeps sets used by features you left on. Check that the profile is installed before removing models."))
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(L("Apagar \(formatFileSize(UInt64(max(total, 0))))", "Remove \(formatFileSize(UInt64(max(total, 0))))"), role: .destructive) { confirm = true }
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

    private func reload() async {
        let catalog = model.catalog
        let result = await Task.detached(priority: .utility) { AIModelStore.status(catalog) }.value
        guard !Task.isCancelled else { return }
        status = result
        selected = selected.filter { id in result.contains { $0.id == id && ($0.bytes ?? 0) > 0 } }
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
