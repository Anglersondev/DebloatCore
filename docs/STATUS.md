# Estado real do DebloatCore

Revisão de 6 de dezembro de 2026, a partir de `3315d05` no PR #1. O código de revisão segue em rascunho. A checagem disponível foi Linux x86_64. O núcleo passou 55 testes em uma cópia de laboratório com Swift 6.4.3. Somente nessa cópia, a importação de `CryptoKit` foi substituída por `Crypto` e foram usados apenas o alvo do núcleo e seus testes. O pacote integral parou em `CryptoKit` no Linux. As sondas, a interface, a distribuição e as métricas do produto requerem execução em um Mac Apple Silicon. [Validação](VALIDACAO.md)

## Cobertura das 42 seções

| Nº | Requisito | Situação | Código e lacuna |
| ---: | --- | --- | --- |
| 1 | Desenvolvimento integral | Parcial | Núcleo, sondas, SwiftUI e CLI presentes. Motores e verificação nativa continuam pendentes. |
| 2 | Produto de otimização | Parcial | Dashboard, diagnósticos, simulação e restauração. Benefício de desempenho ainda sem medição controlada. |
| 3 | Identidade | Parcial | `AppIdentity.swift`, recursos pt-BR/en e metadados do pacote. Revisão de localização e compatibilidade por build pendentes. |
| 4 | Estudo das referências | Parcial | 14 espelhos Git e leitura seletiva de código e licenças na pesquisa privada. Revisão integral de histórico, releases, issues e dependências pendente. |
| 5 | Integração rastreável | Parcial | Operações Swift próprias, registro de referência e propostas no painel privado. Matriz por funcionalidade e validação de reaproveitamento completas pendentes. |
| 6 | Pesquisa macOS | Parcial | Sondas de Mach, libproc, IOKit, CoreGraphics, SystemConfiguration e Security. Validação de APIs no SDK e estudo das áreas restantes pendentes. |
| 7 | Stack nativa | Parcial | SwiftPM com Swift, SwiftUI, AppKit e XCTest. Compilação, link e execução ARM64 pendentes. |
| 8 | Deep Memory | Parcial | `MemoryProbe`, `ProcessProbe`, amostras, pressão, swap e agrupamento. Tendências por PID, limites, alertas e encerramento pendentes. |
| 9 | Deep Debloat | Parcial | Catálogo de 307 rótulos, filtros, simulação e leitura de overrides. Falta validar serviços, permissões, impacto, execução e restauração nativa por build. |
| 10 | Apple Intelligence e mobileconfig | Parcial | Seleção de 14 recursos, XML, exportação, advertências de versão e validação estrutural. Efeito real por canal, inventário de perfis e modelos, remoção e DDM pendentes. |
| 11 | WindowServer e gráficos | Parcial | `GraphicsProbe` e `GraphicsView` exibem medições acessíveis e modos de monitor. Faltam tendências, carga gráfica, captura e testes de ajustes visuais. |
| 12 | CPU, GPU e scheduler | Parcial | `CPUProbe` e `CPUUsageTracker` medem uso e sondam threads e wakeups. Faltam GPU, histórico, políticas e validação nativa. |
| 13 | Developer Engine | Parcial | `WorkloadClassifier` e `WorkloadView` listam executáveis, CPU, footprint e PID pai. Faltam sessão MCP, portas, tendências e análise de workspace. |
| 14 | Browser Engine | Parcial | `WorkloadView` classifica navegadores e auxiliares por bundle. WebKit sem dono identificado aparece separado. Faltam extensões e análise de tendências e sessões. |
| 15 | Persistência | Parcial | `PersistenceProbe` inventaria plists launchd e verifica uma assinatura local sob demanda. Faltam Login Items, extensões, diferenças entre auditorias e histórico. |
| 16 | Desinstalador | Ausente | O núcleo possui quarentena e inversas. Faltam inventário, atribuição de resíduos, seleção e interface do desinstalador. |
| 17 | Limpeza | Parcial | `CleanupPreviewScanner` examina a subpasta de cache escolhida e informa tamanho lógico. Faltam categorias ampliadas, duplicados, ações seletivas e medida de recuperação. |
| 18 | APFS e armazenamento | Parcial | `StorageProbe` consulta volumes e snapshots locais do Time Machine. Faltam diagnóstico de SSD, snapshots APFS mais amplos e histórico de escrita. |
| 19 | Spotlight | Parcial | Inventário de indexação por volume e de processos identificáveis. Exclusões, reconstrução, testes nativos e histórico pendentes. |
| 20 | Energia e térmica | Parcial | `PowerProbe` lê bateria, ciclos, estado térmico e asserções. Faltam histórico, wakeups, diagnóstico de throttling e perfis. |
| 21 | Rede | Parcial | `NetworkProbe` lê interfaces, configuração DNS e proxy. Faltam Wi‑Fi detalhado, tráfego, portas e medições ativas de latência e perda. |
| 22 | Privacidade e segurança | Parcial | Leituras de SIP, FileVault e Gatekeeper, assinatura local e ajustes tipados. Inventário de permissões e auditoria completa pendentes. |
| 23 | Saúde do sistema | Parcial | `HealthProbe` resume metadados de relatórios recentes e exporta contagens e datas. Falta diagnosticar recorrência, causas, inicialização e eventos após atualização. |
| 24 | Otimização inteligente | Parcial | `RecommendationEngine` e prévia por perfil, com verificação de estado e restauração. Faltam comparação de benefício e cobertura ampliada por medições. |
| 25 | Profile Studio | Parcial | 13 perfis, edição, comparação, importação com campos tipados e exportação. Faltam combinação, histórico de revisões e proteções por app. |
| 26 | Laboratório | Ausente | Leituras utilitárias de sysctl dão suporte a sondas existentes. Inventário e interface do laboratório pendentes. |
| 27 | Benchmarks | Parcial | `ObservationRun` e `BenchmarkView` registram janela local, pausas, swap, pressão e consumo do app. CPU/GPU/SSD sintéticos, histórico persistente e cenário M4 Pro ainda pendentes. |
| 28 | Conflitos e compatibilidade | Parcial | `ConflictDetector`, `OperationPlanner` e validação por versão. Operações de alto risco seguem bloqueadas em builds não validados. Falta matriz de macOS e dependências abrangentes. |
| 29 | Recovery Center | Parcial | Diário com bloqueio entre app e CLI, captura de estado, verificação posterior, quarentena e recuperação com simulações XCTest. Faltam testes reais de falha e de permissões no Mac. |
| 30 | Arquitetura e catálogo | Implementada | Alvos separados, catálogo versionado, `SystemOperation`, planejamento, backend, validação e diário. |
| 31 | Helper administrativo | Ausente | O backend recusa operações administrativas. `SMAppService`, XPC, assinatura do cliente e testes permanecem pendentes. |
| 32 | Interface e UX | Parcial | Navegação nativa, rótulos bilíngues, busca por módulo e controle de coleta quando a janela está ativa. Faltam módulos, busca global, favoritos, tema e verificação de VoiceOver. |
| 33 | Dashboard | Parcial | Sondas locais, estado indisponível, recomendações e histórico. Faltam GPU e verificação de medidas e acessibilidade no Mac. |
| 34 | Atualizações do app | Ausente | Identidade aponta para GitHub Releases; cliente de atualização, assinatura e verificação de pacote pendentes. |
| 35 | Contratos de acompanhamento | Implementada | Arquivos públicos de status e compatibilidade. Registro e painel ficam no repositório privado e seguem a regra do proprietário. |
| 36 | Identidade, licença e pesquisa | Parcial | Tela Sobre e identidade própria. Evidências de licenças permanecem privadas. A licença final de distribuição ainda precisa de definição. |
| 37 | Consumo do produto | Parcial | Coleta de baixa frequência com eventos de pressão e pausa em segundo plano; captura local do footprint e CPU. As metas aguardam medições controladas no Mac. |
| 38 | GitHub e distribuição | Parcial | SwiftPM, scripts arm64 para `.app`, `.dmg` e SHA-256. Build, assinatura e notarização nativos pendentes. |
| 39 | Testes | Parcial | 55 XCTest em cópia isolada e testes locais do monitor privado. Faltam execução do pacote no Mac, UI, acessibilidade, helper, permissões, distribuição e desempenho. |
| 40 | Etapas | Parcial | Fundação, leituras e funções selecionadas avançaram. Etapas de módulos, validação e distribuição permanecem abertas. |
| 41 | Trabalho direto | Implementada | Mudanças verificáveis nos dois repositórios e testes locais de simulação, com commits em branches de revisão. |
| 42 | Critérios finais | Parcial | Módulos e distribuição ainda em desenvolvimento. Nenhum caminho de binário produzido nesta revisão. |

O próximo marco é compilar e testar a branch no Mac Apple Silicon, corrigir os diagnósticos do SDK e validar os módulos em leitura. A integração privilegiada depende de testes isolados com assinatura e recuperação verificadas. [Comandos e roteiro de validação](VALIDACAO.md)
