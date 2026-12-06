# MacVeyra

**macOS Optimizer & Debloat** — *Less overhead. More performance.*

[Português](#português) · [English](#english)

## Português

O MacVeyra é um utilitário nativo e gratuito para macOS (Swift e SwiftUI, prioridade Apple Silicon) que mede o Mac, explica o que está consumindo recursos e aplica otimizações com prévia, registro e restauração.

### Recursos presentes no código

- **Dashboard e diagnóstico**: pressão de memória, memória usada, swap, compressão, CPU por núcleo, armazenamento, energia e recomendações baseadas em medições locais (sem pontuações fictícias).
- **Memória**: composição (apps, wired, comprimida, cache de arquivos, recuperável, swap), histórico recente, crescimento do swap e memória agrupada por aplicativo com processos auxiliares. Usa eventos de pressão do sistema, sem polling agressivo.
- **CPU**: uso por núcleo (desempenho e eficiência) e processos com mais CPU.
- **Deep Debloat**: catálogo de 307 serviços launchd em 26 categorias, com risco, overrides observados, busca, filtros, seleção em lote e simulação.
- **Apple Intelligence e MobileConfig Studio**: seleção individual de 14 recursos de IA e de restrições de privacidade, geração local de `.mobileconfig` com identificadores estáveis, validação, prévia XML e instruções de instalação.
- **Perfis**: Seguro, Equilibrado, Extremo, Extremo para desenvolvedores, Sem IA, Privacidade máxima, Economia de bateria, Estação de trabalho, Baixa latência, Mesa mínima, Multitarefa, Multitarefa extrema (Codex, Claude, Canva e navegador) e Personalizado. Duplicar, editar, importar, exportar e comparar. Perfis importados são validados e nunca contêm comandos.
- **Histórico e restauração**: cada alteração passa por diário com gravação antecipada, verificação posterior e restauração individual ou em lote, preservando a diferença entre valor inexistente, falso e personalizado. Transações interrompidas são detectadas ao abrir o app.
- **Privacidade e segurança**: estado do SIP, FileVault e Gatekeeper (somente leitura).
- **CLI `macveyra`**: `info`, `memory`, `top`, `security`, `recommend`, `catalog`, `profiles`, `plan`, `apply`, `history`, `restore`, `recover`, `mobileconfig`.

- **Diagnósticos de leitura** — indexação, WindowServer e monitores, rede local, relatórios de saúde, persistência launchd e inventário de processos de desenvolvimento e navegadores.
- **Simulação de limpeza e observações de desempenho** — tamanhos lógicos em subpastas de cache e medições locais de pressão, swap e consumo do MacVeyra.

A execução das funções do sistema ainda precisa de validação no Mac. Consulte [status por requisito](docs/STATUS.md) e [roteiro de validação](docs/VALIDACAO.md).

### Segurança

- Operações tipadas e lista fechada de ações: catálogos e perfis não executam shell.
- Serviços de segurança, energia, térmicos, atualização e login são protegidos e nunca entram em perfis.
- Itens que o macOS reativa com o SIP ligado ficam bloqueados; o MacVeyra nunca pede para desligar o SIP.
- Operações do sistema (LaunchDaemons) exigem o componente administrativo, ainda não incluído: nesta versão o app só altera o que pertence ao seu usuário.
- Sem telemetria e sem conexão de rede obrigatória.

### Compilar

Requisitos: macOS 14 ou posterior em Apple Silicon, Xcode 15.3+ ou Swift 5.10+.

```bash
swift build            # compila tudo
swift test             # testes do núcleo
swift run MacVeyraApp     # abre o app
swift run macveyra memory
scripts/build_app.sh   # gera dist/MacVeyra.app (assinatura ad hoc)
scripts/make_dmg.sh    # gera o .dmg e o SHA256SUMS.txt
```

O script usa assinatura ad hoc para teste local. A distribuição pelo GitHub Releases depende de assinatura e notarização adequadas.

## English

MacVeyra is a free, native macOS utility (Swift and SwiftUI, Apple silicon first) that measures your Mac, explains what is using resources and applies optimizations with preview, journaling and restore. See the Portuguese section above for the feature list; the app UI is available in Brazilian Portuguese and English.

Build with `swift build`, test with `swift test`, run with `swift run MacVeyraApp`, and package with `scripts/build_app.sh` and `scripts/make_dmg.sh`.
