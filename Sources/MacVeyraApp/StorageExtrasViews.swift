import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Esvaziar a Lixeira pelo próprio Finder (o macOS pede permissão de automação na primeira vez).
struct TrashCard: View {
    @ViewState private var confirm = false
    @ViewState private var message: String?
    @ViewState private var emptying = false

    var body: some View {
        Card(title: L("Lixeira", "Trash"), symbol: "trash") {
            Text(L("Esvaziar apaga de vez o que está na Lixeira. Quem faz é o Finder; na primeira vez o macOS pergunta se o DebloatCore pode controlá-lo.",
                   "Emptying permanently deletes what's in the Trash. Finder does it; the first time macOS asks whether DebloatCore may control it."))
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button(L("Esvaziar Lixeira…", "Empty Trash…"), role: .destructive) { confirm = true }
                    .disabled(emptying)
                Button(L("Abrir Lixeira", "Open Trash")) {
                    NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                }
                if emptying { ProgressView().controlSize(.small) }
            }
            if let message { Text(message).font(.caption) }
        }
        .confirmationDialog(L("Esvaziar a Lixeira?", "Empty the Trash?"), isPresented: $confirm) {
            Button(L("Esvaziar", "Empty"), role: .destructive) { empty() }
        } message: {
            Text(L("Os itens não poderão ser recuperados.", "Items can't be recovered."))
        }
    }

    private func empty() {
        emptying = true
        message = nil
        Task {
            let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                do { try AppRemovalSupport.emptyTrashWithFinder(); return nil } catch { return "\(error)" }
            }.value
            message = failure ?? L("Lixeira esvaziada.", "Trash emptied.")
            emptying = false
        }
    }
}

/// Arquivos grandes e duplicados nas pastas pessoais. Só lista; mover para a Lixeira é escolha item a item.
struct LargeFilesCard: View {
    @ViewState private var large: [FileFinder.File]?
    @ViewState private var dups: [FileFinder.DuplicateSet]?
    @ViewState private var selected = Set<String>()
    @ViewState private var scanning = false
    @ViewState private var comparing = false
    @ViewState private var visibleGroups = 20
    @ViewState private var message: String?
    @ViewState private var confirm = false

    @ViewState private var trashing = false
    /// Tamanho por caminho, montado uma vez por busca: somar a seleção não percorre a lista inteira.
    @ViewState private var sizes: [String: Int64] = [:]
    /// Grupo de cópias de cada arquivo, para nunca deixar marcar todas.
    @ViewState private var copies: [String: [String]] = [:]

    private var selectedBytes: Int64 { selected.reduce(0) { $0 + (sizes[$1] ?? 0) } }

    /// A última cópia que sobrou de um grupo não pode ser marcada.
    private func isLastCopy(_ path: String) -> Bool {
        guard !selected.contains(path), let group = copies[path] else { return false }
        return group.allSatisfy { $0 == path || selected.contains($0) }
    }

    var body: some View {
        Card(title: L("Arquivos grandes e duplicados", "Large and duplicate files"), symbol: "doc.on.doc") {
            Text(L("Procura em Downloads, Mesa, Documentos, Filmes, Música e Imagens. Nada vem marcado; o que você escolher vai para a Lixeira e pode voltar pelo Finder.",
                   "Looks in Downloads, Desktop, Documents, Movies, Music and Pictures. Nothing is preselected; what you choose goes to the Trash and can be put back from Finder."))
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                if scanning {
                    ProgressView(comparing ? L("Conferindo o conteúdo das cópias…", "Comparing file contents…")
                                          : L("Percorrendo as pastas…", "Scanning folders…"))
                        .controlSize(.small)
                    Spacer()
                    Button(L("Cancelar", "Cancel")) { scanning = false }
                } else {
                    Button(large == nil ? L("Procurar arquivos", "Find files") : L("Procurar de novo", "Search again")) {
                        comparing = false
                        scanning = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            if !scanning, let dups, !dups.isEmpty {
                let shown = dups.prefix(visibleGroups)
                Text(L("Duplicados (\(dups.count) grupos)", "Duplicates (\(dups.count) groups)"))
                    .font(.subheadline.weight(.semibold))
                Button(L("Marcar cópias exibidas (mantém a mais antiga)", "Select shown copies (keep the oldest)")) {
                    for set in shown {
                        if let oldest = set.files.first { selected.remove(oldest.path) }
                        for f in set.files.dropFirst() { selected.insert(f.path) }
                    }
                }.controlSize(.small)
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(shown) { set in
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(set.files) { f in fileRow(f) }
                        }
                        Divider()
                    }
                }
                if dups.count > shown.count {
                    Button(L("Mostrar mais grupos", "Show more groups")) { visibleGroups += 20 }
                }
            }
            if !scanning, let large, !large.isEmpty {
                Text(L("Maiores que 500 MB", "Larger than 500 MB")).font(.subheadline.weight(.semibold))
                LazyVStack(alignment: .leading, spacing: 5) { ForEach(large) { f in fileRow(f) } }
            } else if !scanning, large != nil, dups?.isEmpty ?? true {
                Text(L("Nada grande ou repetido encontrado.", "Nothing large or duplicated found.")).foregroundStyle(.secondary)
            }
            if !scanning, !selected.isEmpty {
                Button(L("Mover \(selected.count) para a Lixeira (\(formatFileSize(selectedBytes)))", "Move \(selected.count) to Trash (\(formatFileSize(selectedBytes)))")) { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(trashing)
            }
            if trashing { ProgressView(L("Movendo para a Lixeira…", "Moving to the Trash…")).controlSize(.small) }
            if let message { Text(message).font(.caption) }
        }
        .confirmationDialog(L("Mover \(selected.count) arquivos para a Lixeira?", "Move \(selected.count) files to the Trash?"), isPresented: $confirm) {
            Button(L("Mover para a Lixeira", "Move to Trash"), role: .destructive) { trash() }
        }
        .task(id: scanning) {
            if scanning { await scan() }
        }
    }

    private func fileRow(_ f: FileFinder.File) -> some View {
        let last = isLastCopy(f.path)
        return Toggle(isOn: Binding(get: { selected.contains(f.path) }, set: { if $0 { selected.insert(f.path) } else { selected.remove(f.path) } })) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text((f.path as NSString).lastPathComponent).lineLimit(1)
                    Text((f.path as NSString).deletingLastPathComponent.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(formatFileSize(f.bytes)).monospacedDigit().foregroundStyle(.secondary)
                Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: f.path)]) } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.borderless).help(L("Mostrar no Finder", "Show in Finder"))
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(f.path, forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless).help(L("Copiar caminho", "Copy path"))
            }
        }
        .toggleStyle(.checkbox)
        .disabled(last || trashing)
        .help(last ? L("Última cópia: pelo menos uma precisa ficar.", "Last copy: at least one has to stay.") : "")
    }

    private func scan() async {
        let (phases, continuation) = AsyncStream<Void>.makeStream()
        let worker = Task.detached(priority: .utility) {
            defer { continuation.finish() }
            return FileFinder.scan(isCancelled: { Task.isCancelled }, willCompareContents: { continuation.yield(()) })
        }
        let found = await withTaskCancellationHandler {
            for await _ in phases {
                if !Task.isCancelled { comparing = true }
            }
            return await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled else { return }
        large = found.large
        dups = found.duplicates
        sizes = Dictionary((found.large + found.duplicates.flatMap(\.files)).map { ($0.path, $0.bytes) }, uniquingKeysWith: { a, _ in a })
        indexCopies()
        selected = []
        message = nil
        visibleGroups = 20
        scanning = false
    }

    private func trash() {
        // Confere de novo no disco: só apaga cópias de um grupo se outra continuar no lugar.
        let chosen = selected
        let groups = (dups ?? []).map { $0.files.map(\.path) }
        trashing = true
        message = nil
        Task {
            let (paths, r) = await Task.detached(priority: .userInitiated) {
                let paths = FileFinder.keepingOneCopy(chosen, groups: groups)
                return (paths, FileFinder.moveToTrash(paths))
            }.value
            finishTrash(paths, r, kept: chosen.count - paths.count)
            trashing = false
        }
    }

    private func indexCopies() {
        copies = [:]
        for set in dups ?? [] {
            let paths = set.files.map(\.path)
            for path in paths { copies[path] = paths }
        }
    }

    private func finishTrash(_ paths: [String], _ r: (moved: Int64, failed: [String]), kept: Int) {
        message = L("\(formatFileSize(r.moved)) foram para a Lixeira.", "\(formatFileSize(r.moved)) moved to the Trash.")
            + (r.failed.isEmpty ? "" : L(" \(r.failed.count) não puderam ser movidos.", " \(r.failed.count) couldn't be moved."))
            + (kept == 0 ? "" : L(" \(kept) ficaram porque eram a última cópia.", " \(kept) stayed because they were the last copy."))
        selected = []
        let gone = Set(paths).subtracting(r.failed)
        large = large?.filter { !gone.contains($0.path) }
        dups = dups?.map { var s = $0; s.files.removeAll { gone.contains($0.path) }; return s }.filter { $0.files.count > 1 }
        indexCopies()
    }
}

/// Sobras de apps que não estão mais instalados. Vão para a quarentena (desfazível no Histórico).
struct OrphansCard: View {
    @Environment(AppModel.self) private var model
    @ViewState private var orphans: [OrphanFinder.Orphan]?
    @ViewState private var brokenLinks: [String] = []
    @ViewState private var selected = Set<String>()
    @ViewState private var revision = 0
    @ViewState private var message: String?

    var body: some View {
        Card(title: L("Sobras de apps removidos", "Leftovers from removed apps"), symbol: "shippingbox") {
            Text(L("Ajustes e pastas com o identificador de um app que não está mais no Mac. Confira antes: um app instalado fora de Aplicativos também aparece aqui. Vão para a quarentena e podem voltar pelo Histórico.",
                   "Settings and folders named after an app that's no longer on this Mac. Check first: an app installed outside Applications also shows here. They go to quarantine and can come back from History."))
                .font(.callout).foregroundStyle(.secondary)
            if let orphans {
                if orphans.isEmpty { Text(L("Nenhuma sobra encontrada.", "No leftovers found.")).foregroundStyle(.secondary) }
                ForEach(orphans) { o in
                    Toggle(isOn: Binding(get: { selected.contains(o.path) }, set: { if $0 { selected.insert(o.path) } else { selected.remove(o.path) } })) {
                        HStack {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(o.bundleID)
                                Text(o.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Text(formatFileSize(o.bytes)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                if !selected.isEmpty {
                    Button(L("Mover \(selected.count) para a quarentena", "Move \(selected.count) to quarantine")) { quarantine() }
                        .buttonStyle(.borderedProminent).disabled(model.isBusy)
                }
            } else {
                ProgressView()
            }
            if !brokenLinks.isEmpty {
                Text(L("Comandos do Terminal que apontam para apps removidos:", "Terminal commands that point to removed apps:")).font(.callout)
                ForEach(brokenLinks, id: \.self) { Text($0).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }
            }
            if let message { Text(message).font(.caption) }
        }
        .task(id: revision) {
            let found = await Task.detached(priority: .utility) { (OrphanFinder.scan(), OrphanFinder.brokenCommandLinks()) }.value
            orphans = found.0
            brokenLinks = found.1
            selected = []
        }
    }

    private func quarantine() {
        let paths = Array(selected).sorted()
        Task {
            let plan = await model.plan(paths.map { .quarantine(path: $0) }, title: L("Sobras de apps removidos", "Leftovers from removed apps"))
            guard !plan.executable.isEmpty else { message = plan.blocked.first?.explanation; return }
            model.apply(plan, policy: .continueOnFailure) { report in
                message = report.map { L("\($0.verified) itens na quarentena.", "\($0.verified) items quarantined.") }
                revision += 1
            }
        }
    }
}

/// Apps e conteúdos que vêm com o Mac e podem sair sem afetar o macOS (GarageBand e sons, iMovie, iWork).
struct OptionalAppleContentCard: View {
    @ViewState private var items: [OptionalAppleContent.Item]?
    @ViewState private var selected = Set<String>()
    @ViewState private var confirm = false
    @ViewState private var working = false
    @ViewState private var message: String?
    @ViewState private var revision = 0

    private var chosen: [OptionalAppleContent.Item] { (items ?? []).filter { selected.contains($0.id) } }
    private var chosenBytes: Int64 { chosen.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        Card(title: L("Apps opcionais da Apple", "Optional Apple apps"), symbol: "shippingbox") {
            Text(L("Vêm com o Mac, mas não fazem parte do macOS. Vão para a Lixeira pelo Finder, que pede a sua senha. Para desfazer, use \"Pôr de volta\" na Lixeira.",
                   "They come with the Mac but aren't part of macOS. They go to the Trash through Finder, which asks for your password. To undo, use \"Put Back\" in the Trash."))
                .font(.callout).foregroundStyle(.secondary)
            if let items {
                if items.isEmpty {
                    Text(L("Nenhum deles está instalado.", "None of them are installed.")).foregroundStyle(.secondary)
                } else {
                    ForEach(items) { item in
                        Toggle(isOn: Binding(get: { selected.contains(item.id) },
                                             set: { if $0 { selected.insert(item.id) } else { selected.remove(item.id) } })) {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title.localized)
                                    Text(item.detail.localized).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(formatFileSize(item.bytes)).monospacedDigit()
                            }
                        }
                        .toggleStyle(.checkbox)
                        .disabled(working)
                    }
                    HStack {
                        Spacer()
                        if working { ProgressView().controlSize(.small) }
                        Button(L("Mover para a Lixeira (\(formatFileSize(chosenBytes)))", "Move to Trash (\(formatFileSize(chosenBytes)))"), role: .destructive) {
                            confirm = true
                        }
                        .disabled(chosen.isEmpty || working)
                    }
                }
            } else {
                ProgressView(L("Calculando o espaço…", "Measuring space…"))
            }
            if let message { Text(message).font(.caption) }
        }
        .task(id: revision) {
            let found = await Task.detached(priority: .utility) { OptionalAppleContent.scan() }.value
            items = found
            selected = selected.filter { id in found.contains { $0.id == id } }
        }
        .confirmationDialog(L("Mover para a Lixeira?", "Move to the Trash?"), isPresented: $confirm) {
            Button(L("Mover \(chosen.count) item(ns)", "Move \(chosen.count) item(s)"), role: .destructive) { remove() }
        } message: {
            Text(chosen.map { $0.title.localized }.joined(separator: ", "))
        }
    }

    private func remove() {
        let list = chosen
        if let busy = list.first(where: OptionalAppleContent.isInUse) {
            message = L("Feche o \(busy.title.localized) (ou o GarageBand) antes de remover.",
                        "Quit \(busy.title.localized) (or GarageBand) before removing.")
            return
        }
        working = true
        message = nil
        Task {
            let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                do { try OptionalAppleContent.moveToTrash(list); return nil } catch { return "\(error)" }
            }.value
            let bytes = list.reduce(0) { $0 + $1.bytes }
            message = failure ?? L("Pronto: \(formatFileSize(bytes)) foram para a Lixeira. Esvazie a Lixeira para liberar o espaço.",
                                   "Done: \(formatFileSize(bytes)) moved to the Trash. Empty the Trash to free the space.")
            selected = []
            working = false
            revision += 1
        }
    }
}
