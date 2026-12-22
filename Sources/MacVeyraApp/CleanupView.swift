import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Limpeza em um clique: mostra quanto cada tipo de arquivo temporário ocupa e apaga
/// o que estiver marcado, depois de uma confirmação.
struct CleanupView: View {
    @ViewState private var groups: [CacheCleaner.Group] = []
    @ViewState private var unchecked = Set<CacheCleaner.Category>()
    @ViewState private var scanning = false
    @ViewState private var cleaning = false
    @ViewState private var confirming = false
    @ViewState private var result: CacheCleaner.Result?
    @ViewState private var scanID = 0
    @ViewState private var freeSpace: (before: Int64, after: Int64)?

    private var chosen: [CacheCleaner.Group] { groups.filter { !unchecked.contains($0.category) } }
    private var chosenBytes: Int64 { chosen.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        Card(title: L("Limpeza", "Cleanup"), symbol: "sparkles") {
            Text(L("Apaga arquivos temporários que os apps recriam sozinhos. Seus documentos, fotos, senhas e históricos nunca entram.",
                   "Deletes temporary files that apps recreate on their own. Your documents, photos, passwords and history are never included."))
                .font(.callout).foregroundStyle(.secondary)
            if let result {
                Label(L("Pronto: \(formatFileSize(result.removedBytes)) liberados.", "Done: \(formatFileSize(result.removedBytes)) freed."),
                      systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green).font(.headline)
                if let freeSpace {
                    Text(L("Espaço livre no disco: \(formatFileSize(freeSpace.before)) antes, \(formatFileSize(freeSpace.after)) agora. O macOS pode levar alguns minutos para mostrar todo o espaço.",
                           "Free disk space: \(formatFileSize(freeSpace.before)) before, \(formatFileSize(freeSpace.after)) now. macOS may take a few minutes to show all the space."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !result.skipped.isEmpty {
                    Text(L("\(result.skipped.count) item(ns) em uso ou protegidos pelo macOS ficaram no lugar.",
                           "\(result.skipped.count) item(s) in use or protected by macOS were left in place."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if scanning {
                ProgressView(L("Calculando o espaço…", "Measuring space…"))
            } else if groups.isEmpty {
                Text(L("Nada para limpar agora.", "Nothing to clean right now.")).foregroundStyle(.secondary)
            } else {
                ForEach(groups) { group in
                    Toggle(isOn: Binding(get: { !unchecked.contains(group.category) },
                                         set: { if $0 { unchecked.remove(group.category) } else { unchecked.insert(group.category) } })) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.category.title.localized)
                                Text(group.category.detail.localized).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(formatFileSize(group.bytes)).monospacedDigit().fontWeight(.medium)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .disabled(cleaning)
                    DisclosureGroup(L("Ver o que entra (\(group.items.count))", "See what's included (\(group.items.count))")) {
                        ForEach(group.items.prefix(15), id: \.path) { item in
                            HStack {
                                Text(item.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(formatFileSize(item.bytes)).monospacedDigit()
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        if group.items.count > 15 {
                            Text(L("e mais \(group.items.count - 15) menores", "and \(group.items.count - 15) smaller ones"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                    .padding(.leading, 20)
                    Divider()
                }
                HStack {
                    Button(L("Calcular de novo", "Measure again")) { scanID += 1 }.disabled(cleaning)
                    Spacer()
                    if cleaning { ProgressView().controlSize(.small) }
                    Button(L("Limpar \(formatFileSize(chosenBytes))", "Clean \(formatFileSize(chosenBytes))")) { confirming = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(chosen.isEmpty || cleaning)
                }
            }
        }
        .confirmationDialog(L("Limpar \(formatFileSize(chosenBytes))?", "Clean \(formatFileSize(chosenBytes))?"), isPresented: $confirming) {
            Button(L("Limpar", "Clean"), role: .destructive) { Task { await clean() } }
        } message: {
            Text(L("Arquivos temporários são apagados de vez (instaladores e apps removidos vão para a Lixeira). Os apps recriam o que precisarem; alguns podem abrir um pouco mais devagar na primeira vez.",
                   "Temporary files are deleted permanently (installers and removed apps go to the Trash). Apps recreate what they need; some may open a bit slower the first time."))
        }
        .task(id: scanID) {
            scanning = true
            let worker = Task.detached(priority: .utility) { CacheCleaner.scan(isCancelled: { Task.isCancelled }) }
            let found = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled else { return }
            groups = found
            unchecked = Set(found.map(\.category).filter { !$0.selectedByDefault })
            scanning = false
        }
    }

    private func clean() async {
        cleaning = true
        let selected = chosen
        let before = Self.availableSpace()
        result = await Task.detached(priority: .userInitiated) { CacheCleaner.clean(selected) }.value
        if let before, let after = Self.availableSpace() { freeSpace = (before, after) } else { freeSpace = nil }
        cleaning = false
        scanID += 1
    }

    /// Espaço livre real no disco da conta (o mesmo número que o Finder mostra).
    private static func availableSpace() -> Int64? {
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}
