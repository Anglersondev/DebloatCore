import MacVeyraCore
import SwiftUI

struct CleanupPreviewView: View {
    private struct Scan: Identifiable {
        let directory: URL
        let id = UUID()
    }

    @ViewState private var folders: [URL] = []
    @ViewState private var directory: URL?
    @ViewState private var scan: Scan?
    @ViewState private var result: CleanupPreview?
    @ViewState private var failure: String?
    @ViewState private var loadingFolders = true

    private var scanner: CleanupPreviewScanner {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches", isDirectory: true)
        return CleanupPreviewScanner(cacheRoot: root)
    }

    var body: some View {
        Card(title: L("Simulação de limpeza", "Cleanup preview"), symbol: "tray") {
            Text(L("Escolha uma subpasta do cache. A simulação mostra os maiores arquivos e mantém todos no lugar.",
                   "Choose a cache folder. The preview shows the largest files and leaves them in place."))
                .font(.callout).foregroundStyle(.secondary)
            if loadingFolders {
                LoadingOrEmpty(text: L("Lendo pastas de cache…", "Reading cache folders…"))
            } else if folders.isEmpty && failure == nil {
                Text(L("Nenhuma pasta de cache disponível.", "No cache folders available.")).foregroundStyle(.secondary)
            } else if !folders.isEmpty {
                HStack {
                    Picker(L("Pasta de cache", "Cache folder"), selection: $directory) {
                        ForEach(folders, id: \.self) { folder in
                            Text(folder.lastPathComponent).tag(Optional(folder))
                        }
                    }
                    .disabled(scan != nil)
                    if scan != nil {
                        Button(L("Cancelar", "Cancel")) { scan = nil }
                    } else {
                        Button(L("Simular limpeza", "Preview cleanup")) {
                            if let directory { scan = Scan(directory: directory) }
                        }.disabled(directory == nil)
                    }
                }
            }
            if scan != nil { ProgressView(L("Inspecionando arquivos…", "Inspecting files…")) }
            if let failure { Text(failure).foregroundStyle(.red) }
            if let result {
                Text(L("\(result.inspected) itens examinados · tamanho lógico",
                       "\(result.inspected) items scanned · logical size")).font(.caption)
                if result.hadReadError || result.reachedLimit {
                    Text(L("Resultado parcial. A simulação limita o tempo e o tamanho da busca e pula itens inacessíveis.",
                           "Partial results. The preview limits scan time and size and skips inaccessible items."))
                        .foregroundStyle(.secondary)
                }
                if result.items.isEmpty {
                    Text(L("Nenhum arquivo regular encontrado.", "No regular files found.")).foregroundStyle(.secondary)
                }
                LazyVStack(alignment: .leading) {
                    ForEach(result.items) { item in
                        HStack {
                            Text(item.relativePath).lineLimit(1).help(item.relativePath).textSelection(.enabled)
                            Spacer()
                            Text(formatBytes(item.logicalBytes)).monospacedDigit()
                        }
                    }
                }
            }
        }
        .task {
            let scanner = scanner
            let task = Task.detached(priority: .utility) { try scanner.folders() }
            do {
                let result = try await withTaskCancellationHandler(operation: { try await task.value },
                                                                    onCancel: { task.cancel() })
                guard !Task.isCancelled else { return }
                folders = result
                directory = result.first
            } catch {
                guard !Task.isCancelled else { return }
                failure = error.localizedDescription
            }
            loadingFolders = false
        }
        .onChange(of: directory) { _, _ in
            result = nil
            if !loadingFolders { failure = nil }
        }
        .task(id: scan?.id) {
            guard let request = scan else { return }
            result = nil
            failure = nil
            let scanner = scanner
            let task = Task.detached(priority: .utility) { try scanner.scan(directory: request.directory) }
            do {
                let preview = try await withTaskCancellationHandler(operation: { try await task.value },
                                                                    onCancel: { task.cancel() })
                guard !Task.isCancelled, scan?.id == request.id else { return }
                result = preview
            } catch {
                guard !Task.isCancelled, scan?.id == request.id else { return }
                failure = error.localizedDescription
            }
            scan = nil
        }
    }
}
