import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct SleepSettingsCard: View {
    @ViewState private var settings: [SleepSettings.Setting]?

    var body: some View {
        Card(title: L("Repouso", "Sleep"), symbol: "moon") {
            Text(L("Estes ajustes pedem senha de administrador, então o DebloatCore mostra o comando para você colar no Terminal. Hibernação, proteção térmica e da bateria nunca são sugeridas.",
                   "These settings need an administrator password, so DebloatCore shows the command for you to paste into Terminal. Hibernation, thermal and battery protections are never suggested."))
                .font(.callout).foregroundStyle(.secondary)
            if let settings {
                ForEach(settings) { s in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title.localized)
                            Text(s.detail.localized).font(.caption).foregroundStyle(.secondary)
                            Text(s.values.sorted { $0.key < $1.key }.map { "\($0.key == "AC Power" ? L("na tomada", "on power") : L("na bateria", "on battery")): \($0.value == "1" ? L("ligado", "on") : L("desligado", "off"))" }.joined(separator: " · "))
                                .font(.caption)
                        }
                        Spacer()
                        if s.isSuggested {
                            Label(L("já desligado", "already off"), systemImage: "checkmark").font(.caption).foregroundStyle(.green)
                        } else {
                            Button(L("Copiar comando", "Copy command")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(s.command, forType: .string)
                            }.controlSize(.small).help(s.command)
                        }
                    }
                    Divider()
                }
            } else {
                ProgressView()
            }
        }
        .task { settings = await Task.detached(priority: .utility) { SleepSettings.read() }.value }
    }
}

/// O Desolarium desliga o Liquid Glass por app injetando código nos apps, o que exige desativar
/// o SIP e a validação de bibliotecas. O DebloatCore não faz isso; oferece só os caminhos da Apple.
struct LiquidGlassCard: View {
    var body: some View {
        Card(title: "Liquid Glass", symbol: "drop") {
            Text(L("Desligar o Liquid Glass só em alguns apps exige injetar código neles com o SIP desligado, então o DebloatCore não faz isso. A chave antiga por app parou de funcionar no macOS 26.1. O que a Apple oferece vale para o sistema todo:",
                   "Turning Liquid Glass off for specific apps requires injecting code into them with SIP off, so DebloatCore doesn't do it. The old per-app key stopped working in macOS 26.1. What Apple offers applies system-wide:"))
                .font(.callout).foregroundStyle(.secondary)
            Text(L("• Aparência › Liquid Glass: \"Tingido\" deixa menus e barras mais opacos.\n• Acessibilidade › Tela › Reduzir transparência: remove quase todo o efeito de vidro e alivia a GPU.",
                   "• Appearance › Liquid Glass: \"Tinted\" makes menus and bars more opaque.\n• Accessibility › Display › Reduce transparency: removes most of the glass effect and eases the GPU."))
                .font(.callout)
            HStack {
                Button(L("Abrir Aparência", "Open Appearance")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Appearance-Settings.extension")!)
                }
                Button(L("Abrir Acessibilidade › Tela", "Open Accessibility › Display")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Display")!)
                }
            }
        }
    }
}
