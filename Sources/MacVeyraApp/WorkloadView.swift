import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct WorkloadView: View {
    @EnvironmentObject private var model: AppModel
    @ViewState private var search = ""

    let kind: Kind

    enum Kind { case developer, browsers }

    private struct Row: Identifiable {
        let process: ProcessSample
        let workload: String
        var id: Int32 { process.pid }
    }

    private var rows: [Row] {
        model.processes.compactMap { process in
            let workload: String?
            switch kind {
            case .developer:
                workload = WorkloadClassifier.developer(executable: process.path, appBundle: process.appBundlePath)?.rawValue
            case .browsers:
                let browser = WorkloadClassifier.browser(executable: process.path, appBundle: process.appBundlePath)
                workload = browser == .webKit ? L("WebKit sem app identificado", "WebKit without identified app") : browser?.rawValue
            }
            guard let workload else { return nil }
            return Row(process: process, workload: workload)
        }.sorted { left, right in
            let a = left.process.footprintBytes ?? 0
            let b = right.process.footprintBytes ?? 0
            return a == b ? left.id < right.id : a > b
        }
    }

    private var description: String {
        switch kind {
        case .developer:
            return L("Inventário dos executáveis identificados. O PID pai indica a relação observada nesta amostra.",
                     "Inventory of identified executables. The parent PID reports the observed relationship in this sample.")
        case .browsers:
            return L("Inventário por processo, incluindo auxiliares identificados pelo bundle. A medição disponível é do processo.",
                     "Inventory by process, including helpers identified by bundle. Available measurements are per process.")
        }
    }

    var body: some View {
        let all = rows
        let filtered = search.isEmpty ? all : all.filter {
            $0.workload.localizedCaseInsensitiveContains(search) || $0.process.name.localizedCaseInsensitiveContains(search)
        }
        VStack(alignment: .leading, spacing: 12) {
            Text(description).font(.callout).foregroundStyle(.secondary)
            if filtered.isEmpty {
                ContentUnavailableView(!model.sampled ? L("Aguardando amostra de processos", "Waiting for process sample") :
                    all.isEmpty ? L("Nenhum executável identificado", "No matching executable identified") :
                    L("Nenhum resultado da busca", "No search results"), systemImage: "list.bullet")
            } else {
                Table(filtered) {
                    TableColumn(L("Grupo", "Group")) { row in Text(row.workload) }
                    TableColumn(L("Processo", "Process")) { row in Text(row.process.name) }
                    TableColumn("PID") { row in Text(String(row.id)).monospacedDigit() }.width(70)
                    TableColumn(L("PID pai", "Parent PID")) { row in Text(String(row.process.ppid)).monospacedDigit() }.width(78)
                    TableColumn("Footprint") { row in
                        Text(row.process.footprintBytes.map { formatBytes($0) } ?? "—").monospacedDigit()
                    }.width(100)
                    TableColumn("CPU") { row in
                        Text(model.processCPU[row.id].map { String(format: "%.1f%%", $0) } ?? "—").monospacedDigit()
                    }.width(74)
                }
            }
        }
        .padding()
        .searchable(text: $search)
    }
}
