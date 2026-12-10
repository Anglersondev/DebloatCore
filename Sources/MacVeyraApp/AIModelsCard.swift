import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Modelos da Apple Intelligence já baixados e a remoção deles (EXPERIMENTAL; ideia do RemoveMacAI/pared, MIT).
struct AIModelsCard: View {
    @EnvironmentObject var model: AppModel
    @ViewState private var status: [AIModelStore.Status] = []
    @ViewState private var selected = Set<String>()
    @ViewState private var loading = true
    @ViewState private var working = false
    @ViewState private var confirm = false
    @ViewState private var message: String?

    private var total: Int64 { status.filter { selected.contains($0.id) }.compactMap(\.bytes).reduce(0, +) }

    var body: some View {
        Card(title: L("Modelos de IA baixados", "Downloaded AI models"), symbol: "externaldrive.badge.minus") {
            Text(L("EXPERIMENTAL · usa uma interface interna da Apple. Apagar libera espaço, mas o macOS baixa de novo se o recurso continuar ligado. Para não voltar, gere o perfil abaixo com \"Bloquear downloads\" marcado.",
                   "EXPERIMENTAL · uses an internal Apple interface. Removing frees space, but macOS downloads them again while the feature stays on. To keep them away, build the profile below with \"Block downloads\" checked."))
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
                            Text(s.bytes.map { $0 > 0 ? formatBytes(UInt64($0)) : L("não baixado", "not downloaded") } ?? "—")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .disabled((s.bytes ?? 0) == 0)
                }
                HStack {
                    Button(L("Apagar \(formatBytes(UInt64(max(total, 0))))", "Remove \(formatBytes(UInt64(max(total, 0))))"), role: .destructive) { confirm = true }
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
        let result = await Task.detached { AIModelStore.status(catalog) }.value
        status = result
        selected = selected.filter { id in result.contains { $0.id == id && ($0.bytes ?? 0) > 0 } }
        loading = false
    }

    private func remove() {
        let sets = status.filter { selected.contains($0.id) }.map(\.modelSet)
        working = true
        Task {
            let error = await Task.detached { () -> String? in
                do { try AIModelStore.remove(sets); return nil } catch { return "\(error)" }
            }.value
            message = error ?? L("Pedido enviado. O macOS apaga os arquivos no próprio ritmo.", "Request sent. macOS deletes the files at its own pace.")
            working = false
            selected = []
            await reload()
        }
    }
}
