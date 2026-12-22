import AppKit
import MacVeyraSystem
import SwiftUI

struct MenuBarMonitor: View {
    @Environment(\.openWindow) private var openWindow
    @ViewState private var memory: MemorySnapshot?
    @ViewState private var cpu: CPULoad?
    @ViewState private var disk: Int64?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("DebloatCore", systemImage: "gauge.with.dots.needle.67percent").font(.headline)
            LabeledContent("CPU", value: cpu.map { String(format: "%.0f%%", $0.total * 100) } ?? "—")
            LabeledContent(L("Memória usada", "Memory used"), value: memory.map { formatBytes($0.used) } ?? "—")
            LabeledContent(L("Pressão de memória", "Memory pressure"),
                           value: memory.map { MemoryPressureLevelText(raw: $0.pressure.rawValue).text } ?? "—")
            LabeledContent(L("Disco disponível", "Disk available"), value: disk.map { formatFileSize($0) } ?? "—")
            Divider()
            Button(L("Abrir DebloatCore", "Open DebloatCore")) {
                openWindow(id: "main")
                NSApp.activate()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .frame(width: 284)
        .task {
            let probe = CPUProbe()
            disk = await Task.detached(priority: .utility) {
                try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                    .volumeAvailableCapacityForImportantUsage
            }.value
            while !Task.isCancelled {
                let reading = await Task.detached(priority: .utility) { (MemoryProbe.snapshot(), probe.sample()) }.value
                guard !Task.isCancelled else { return }
                (memory, cpu) = reading
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
            }
        }
    }
}
