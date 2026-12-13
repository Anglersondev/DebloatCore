import AppKit
import MacVeyraCore
import SwiftUI

/// Aviso quando o macOS muda ou passa da última versão revista no DebloatCore.
struct MacOSReviewCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sources = model.sources
        let current = model.currentMacOSLabel
        Card(title: "macOS", symbol: "apple.logo") {
            LabeledContent(L("Neste Mac", "On this Mac"), value: current)
            if let tested = sources.catalog?.testedMacOS {
                LabeledContent(L("Última versão revista no DebloatCore", "Last version reviewed in DebloatCore"),
                               value: tested.description)
                if model.info.macOS > tested {
                    Label(L("Este macOS é mais novo do que o último revisto. Vale pedir uma revisão das funções que mexem no sistema.",
                            "This macOS is newer than the last one reviewed. It's worth asking for a review of the features that change the system."),
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            if sources.macOSChanged(current: current) {
                HStack {
                    Label(L("O macOS foi atualizado desde a última vez: era \(sources.lastSeenMacOS ?? "").",
                            "macOS was updated since last time: it was \(sources.lastSeenMacOS ?? "")."),
                          systemImage: "sparkles")
                    Spacer()
                    Button(L("Entendi", "Got it")) { sources.acknowledgeMacOS(current) }
                }
                Text(L("Atualizações do macOS costumam religar serviços e desfazer ajustes. Se algo voltou, aparece aqui embaixo.",
                       "macOS updates often turn services back on and undo settings. If anything came back, it shows below."))
                    .font(.caption).foregroundStyle(.secondary)
                RebootCheckCard(compact: true)
            }
        }
    }
}

/// Novidades publicadas pelos projetos de referência desde a última revisão.
struct SourceNewsCard: View {
    @Environment(AppModel.self) private var model
    @ViewState private var copied = false

    var body: some View {
        let sources = model.sources
        let pending = sources.pendingNews
        Card(title: L("Novidades das fontes", "News from the source projects"), symbol: "dot.radiowaves.left.and.right") {
            Text(L("Projetos que inspiraram o DebloatCore. Quando um deles muda, a novidade aparece aqui para entrar numa próxima versão. O app só lê os títulos públicos no GitHub: nada é baixado nem instalado.",
                   "Projects that inspired DebloatCore. When one of them changes, the news shows up here so it can go into a future version. The app only reads public titles on GitHub: nothing is downloaded or installed."))
                .font(.callout).foregroundStyle(.secondary)
            Text(statusLine(sources: sources, pendingCount: pending.count))
                .font(.callout)
            HStack {
                Button(L("Verificar agora", "Check now")) { Task { await sources.check() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(sources.isChecking || sources.catalog == nil)
                Button(copied ? L("Copiado", "Copied") : L("Copiar resumo", "Copy summary")) { copySummary() }
                    .disabled(pending.isEmpty && !model.isNewerThanTestedMacOS)
                if !pending.isEmpty {
                    Button(L("Marcar tudo como visto", "Mark all as seen")) { sources.markAllSeen() }
                }
                if sources.isChecking { ProgressView().controlSize(.small) }
            }
            ForEach(pending, id: \.source.id) { item in
                Divider()
                SourceNewsRow(item: item)
            }
            ForEach(problems(sources), id: \.self) { line in
                Text(line).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func statusLine(sources: SourceUpdates, pendingCount: Int) -> String {
        if sources.isChecking { return L("Consultando o GitHub…", "Checking GitHub…") }
        guard let checked = sources.report?.checkedAt else {
            return L("Ainda não verificado.", "Not checked yet.")
        }
        let when = checked.formatted(.relative(presentation: .named))
        if pendingCount == 0 {
            return L("Tudo em dia. Última verificação: \(when).", "All up to date. Last check: \(when).")
        }
        return L("\(pendingCount) projeto(s) com novidade. Última verificação: \(when).",
                 "\(pendingCount) project(s) with news. Last check: \(when).")
    }

    /// Projetos que não puderam ser consultados, em linguagem simples.
    private func problems(_ sources: SourceUpdates) -> [String] {
        guard let catalog = sources.catalog, let report = sources.report else { return [] }
        return catalog.sources.compactMap { source -> String? in
            let text: String
            switch report.statuses[source.id]?.problem {
            case .none, .notConfigured?:
                return nil
            case .notFound?:
                text = L("repositório não encontrado; o endereço pode ter mudado.",
                         "repository not found; the address may have changed.")
            case .rateLimited(let until)?:
                if let time = until?.formatted(date: .omitted, time: .shortened) {
                    text = L("o GitHub pediu uma pausa. Tente depois das \(time).", "GitHub asked for a pause. Try after \(time).")
                } else {
                    text = L("o GitHub pediu uma pausa. Tente daqui a uma hora.", "GitHub asked for a pause. Try again in an hour.")
                }
            case .failed?:
                text = L("não deu para consultar agora.", "couldn't be checked right now.")
            }
            return "\(source.name): \(text)"
        }
    }

    private func copySummary() {
        let tested = model.sources.catalog?.testedMacOS
        let text = UpstreamSummary.markdown(news: model.sources.pendingNews,
                                            macOS: tested.map { (model.currentMacOSLabel, $0) },
                                            appVersion: AppIdentity.displayVersion)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
    }
}

private struct SourceNewsRow: View {
    @Environment(AppModel.self) private var model
    let item: UpstreamNews

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.source.name).font(.headline)
                    Text(L("Usado em: \(item.source.usedFor.localized)", "Used for: \(item.source.usedFor.localized)"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(L("Marcar como visto", "Mark as seen")) { model.sources.markSeen(item) }
                    .controlSize(.small)
            }
            ForEach(item.releases, id: \.url) { release in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Link(release.title, destination: release.url).fontWeight(.medium)
                        if release.isPrerelease {
                            Text(L("prévia", "pre-release")).font(.caption2)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.15)))
                        }
                        Text(release.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !release.notes.isEmpty {
                        Text(release.notes).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(6).textSelection(.enabled)
                    }
                }
            }
            if !item.commits.isEmpty {
                Text(L("\(item.commits.count)\(item.hasMoreCommits ? "+" : "") mudança(s) no código:",
                       "\(item.commits.count)\(item.hasMoreCommits ? "+" : "") code change(s):"))
                    .font(.caption.weight(.semibold))
                ForEach(item.commits.prefix(5), id: \.sha) { commit in
                    Link("• " + commit.message, destination: commit.url)
                        .font(.caption).lineLimit(1)
                }
                if item.commits.count > 5 || item.hasMoreCommits, let url = item.source.commitsURL {
                    Link(L("Ver todas no GitHub", "See all on GitHub"), destination: url).font(.caption)
                }
            }
        }
    }
}

/// Créditos aos projetos que cederam código ou ideias.
struct CreditsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card(title: L("Créditos", "Credits"), symbol: "book.closed") {
            Text(L("O DebloatCore existe graças a estes projetos. Código só foi adaptado de projetos com licença MIT, com o aviso mantido em THIRD_PARTY_NOTICES.md. Dos demais, só a ideia foi refeita do zero.",
                   "DebloatCore exists thanks to these projects. Code was only adapted from MIT-licensed projects, with the notice kept in THIRD_PARTY_NOTICES.md. From the others, only the idea was rebuilt from scratch."))
                .font(.callout).foregroundStyle(.secondary)
            ForEach(model.sources.catalog?.sources ?? [], id: \.id) { source in
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if let url = source.url {
                            Link(source.name, destination: url).fontWeight(.medium)
                        } else {
                            Text(source.name).fontWeight(.medium)
                        }
                        if !source.author.isEmpty, source.author != source.name {
                            Text(L("por \(source.author)", "by \(source.author)")).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(source.license.isEmpty ? L("Sem licença declarada", "No license declared") : source.license)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    }
                    Text("\(relation(source.relation)) · \(source.usedFor.localized)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func relation(_ value: UpstreamSource.Relation) -> String {
        switch value {
        case .adapted: return L("Código adaptado", "Adapted code")
        case .inspired: return L("Ideia refeita do zero", "Idea rebuilt from scratch")
        case .reference: return L("Consultado", "Consulted")
        }
    }
}
