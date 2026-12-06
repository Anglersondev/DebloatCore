import AppKit
import MacVeyraCore
import SwiftUI

struct CleanupPreviewView: View {
    @ViewState private var directory: URL?
    @ViewState private var result: CleanupPreview?
    @ViewState private var failure: String?
    @ViewState private var loading = false
    @ViewState private var revision = 0

    private let cacheRoot = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches", isDirectory: true)

    var body: some View {
        Card(title: L("Simulação de limpeza", "Cleanup preview"), symbol: "tray") {
            Text(L("Escolha uma subpasta do cache do usuário. A prévia mostra os maiores arquivos pelo tamanho lógico.",
                   "Choose a subfolder of your user cache. The preview lists the largest files by logical size."))
                .font(.caption).foregroundStyle(.secondary)
            Button(L("Escolher pasta de cache…", "Choose cache folder…")) { chooseDirectory() }.disabled(loading)
            if let directory { Text(directory.lastPathComponent).textSelection(.enabled) }
            if loading { ProgressView(L("Inspecionando arquivos…", "Inspecting files…")) }
            if let failure { Text(failure).foregroundStyle(.red) }
            if let result {
                Text(L("\(result.inspected) itens examinados · até 100 arquivos exibidos",
                       "\(result.inspected) items scanned · up to 100 files shown")).font(.caption)
                if result.hadReadError || result.reachedLimit {
                    Text(L("A leitura foi parcial por permissão ou pelo limite da inspeção.",
                           "The scan was partial due to permissions or the scan limit.")).foregroundStyle(.secondary)
                }
                if result.items.isEmpty {
                    Text(L("Nenhum arquivo regular com tamanho informado.", "No regular files with a reported size."))
                        .foregroundStyle(.secondary)
                }
                ForEach(result.items) { item in
                    HStack {
                        Text(item.relativePath).lineLimit(1).help(item.relativePath).textSelection(.enabled)
                        Spacer()
                        Text(formatBytes(item.logicalBytes)).monospacedDigit()
                    }
                }
            }
        }
        .task(id: revision) {
            guard let directory else { return }
            result = nil
            failure = nil
            loading = true
            let scanner = CleanupPreviewScanner(cacheRoot: cacheRoot)
            let task = Task.detached(priority: .utility) { try scanner.scan(directory: directory) }
            do {
                let preview = try await withTaskCancellationHandler(operation: { try await task.value },
                                                                    onCancel: { task.cancel() })
                guard !Task.isCancelled else { return }
                result = preview
            } catch {
                if !Task.isCancelled { failure = String(describing: error) }
            }
            if !Task.isCancelled { loading = false }
        }
    }

    @MainActor
    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.directoryURL = cacheRoot
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = false
        if panel.runModal() == .OK, let url = panel.url {
            directory = url
            revision += 1
        }
    }
}
