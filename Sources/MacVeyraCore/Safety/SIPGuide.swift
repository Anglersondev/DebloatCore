import Foundation

/// Guia para desligar ou religar a Proteção da Integridade do Sistema (SIP).
///
/// O DebloatCore nunca altera o SIP: em Macs com Apple Silicon, `csrutil` só muda a política
/// de segurança a partir do modo de recuperação, aberto pelo botão de ligar. O app mostra os
/// passos, e os itens que dependem do SIP só são liberados quando `csrutil status` confirma
/// o SIP desligado (`SystemContext.sipEnabled == false`).
///
/// Referências: Apple, "Disabling and Enabling System Integrity Protection"
/// (https://developer.apple.com/documentation/security/disabling-and-enabling-system-integrity-protection)
/// e o README do mac-os-debloat (MIT, Oleksandr Krupko), que mediu em VMs com macOS 26.5
/// que, com o SIP ativo, o launchd descarta no boot as desativações dos serviços marcados
/// como `[sip-off]`. Esse comportamento ainda não foi validado pelo DebloatCore neste Mac.
public enum SIPGuide {
    public enum Direction: String, CaseIterable, Sendable {
        /// Desligar o SIP para liberar os serviços marcados como exigindo SIP desligado.
        case disable
        /// Religar o SIP (recomendado quando não houver mais motivo para deixá-lo desligado).
        case enable
    }

    /// Comando a digitar no Terminal do modo de recuperação. Nunca é executado pelo app.
    public static func recoveryCommand(_ d: Direction) -> String {
        d == .disable ? "csrutil disable" : "csrutil enable"
    }

    public static func steps(_ d: Direction) -> [LocalizedText] {
        [
            LocalizedText(ptBR: "Salve seu trabalho e desligue o Mac (menu Apple › Desligar).",
                          en: "Save your work and shut down the Mac (Apple menu › Shut Down)."),
            LocalizedText(ptBR: "Mantenha o botão de ligar pressionado até aparecer \"Carregando opções de inicialização\". Em Macs com Intel, ligue segurando Command (⌘) + R.",
                          en: "Press and hold the power button until \"Loading startup options\" appears. On Intel Macs, start up holding Command (⌘)-R."),
            LocalizedText(ptBR: "Clique em Opções e depois em Continuar. Escolha um usuário administrador e digite a senha dele.",
                          en: "Click Options, then Continue. Choose an administrator account and enter its password."),
            LocalizedText(ptBR: "Na barra de menus, abra Utilitários › Terminal.",
                          en: "From the menu bar, choose Utilities › Terminal."),
            LocalizedText(ptBR: "Digite \(recoveryCommand(d)) e pressione Return. Confirme com y e informe usuário e senha de administrador se forem pedidos.",
                          en: "Type \(recoveryCommand(d)) and press Return. Confirm with y and enter an administrator name and password if asked."),
            LocalizedText(ptBR: "Feche o Terminal e reinicie pelo menu Apple › Reiniciar.",
                          en: "Quit Terminal and restart from the Apple menu › Restart."),
            d == .disable
                ? LocalizedText(ptBR: "Abra o DebloatCore de novo. Com o SIP desligado confirmado, os serviços marcados com cadeado ficam disponíveis no Deep Debloat.",
                                en: "Open DebloatCore again. Once SIP is confirmed off, services marked with a lock become available in Deep Debloat.")
                : LocalizedText(ptBR: "Abra o DebloatCore e confira em Privacidade e segurança que o SIP aparece como ativo.",
                                en: "Open DebloatCore and check in Privacy & Security that SIP shows as on."),
        ]
    }

    /// O que se perde com o SIP desligado. Mostrado antes do aceite dos riscos.
    public static let risks: [LocalizedText] = [
        LocalizedText(ptBR: "Processos com privilégio de administrador passam a poder alterar arquivos protegidos do macOS. Um app malicioso que obtenha sua senha causa muito mais estrago.",
                      en: "Processes with administrator privileges can modify protected macOS files. Malware that gets your password can do far more damage."),
        LocalizedText(ptBR: "Extensões de kernel sem assinatura podem ser carregadas.",
                      en: "Unsigned kernel extensions can be loaded."),
        LocalizedText(ptBR: "Em Macs com Apple Silicon, apps de iPhone e iPad deixam de abrir enquanto o SIP estiver desligado.",
                      en: "On Apple silicon Macs, iPhone and iPad apps stop opening while SIP is off."),
        LocalizedText(ptBR: "A Apple recomenda manter o SIP ligado. Desligue só se você entende essas consequências, e religue quando não precisar mais.",
                      en: "Apple recommends keeping SIP on. Turn it off only if you understand these consequences, and turn it back on when you no longer need it."),
    ]

    /// Observações sobre o efeito nos serviços.
    public static let notes: [LocalizedText] = [
        LocalizedText(ptBR: "O DebloatCore não desliga nem liga o SIP. Ele só mostra os passos e detecta o estado com csrutil status.",
                      en: "DebloatCore never turns SIP off or on. It only shows the steps and reads the state with csrutil status."),
        LocalizedText(ptBR: "Serviços do sistema (LaunchDaemons) continuam exigindo o componente administrativo, mesmo com o SIP desligado.",
                      en: "System services (LaunchDaemons) still require the administrative helper, even with SIP off."),
        LocalizedText(ptBR: "Segundo medições publicadas pelo mac-os-debloat, com o SIP ligado o macOS volta a ativar esses serviços no boot. Religar o SIP depois de aplicar pode desfazer as desativações. Isso ainda não foi validado pelo DebloatCore.",
                      en: "According to measurements published by mac-os-debloat, with SIP on macOS re-enables these services at boot. Turning SIP back on after applying may undo the changes. DebloatCore has not validated this yet."),
        LocalizedText(ptBR: "Atualizações do macOS podem reativar serviços. Confira o Deep Debloat depois de cada atualização.",
                      en: "macOS updates may re-enable services. Check Deep Debloat after each update."),
    ]

    public static let appleSupportURL = URL(string: "https://support.apple.com/102149")!
}
