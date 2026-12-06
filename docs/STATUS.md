# Estado real do DebloatCore

Revisão de 6 de dezembro de 2026, na branch do PR #2. O pacote completo compilou e executou em Apple M4 Pro com 24 GB, macOS 27.3 (26C5056a), Apple Swift 6.4.2 e SDK 27.2. As Command Line Tools não incluem XCTest. Um executor isolado executou os 63 corpos de teste com asserções locais, incluindo recuperação com backend em memória e a correção de caminhos da prévia de cache. O aplicativo e a imagem de disco foram gerados e verificados com assinatura ad hoc. [Validação](VALIDACAO.md)

## Cobertura das 42 seções

| Nº | Requisito | Situação | Código e lacuna |
| ---: | --- | --- | --- |
| 1 | Desenvolvimento integral | Parcial | Núcleo, sondas, SwiftUI e CLI compilados em ARM64. Faltam motores de manutenção e validação por versão e build do macOS. |
| 2 | Produto de otimização | Parcial | Dashboard, diagnósticos, simulação e restauração. Benefício de desempenho ainda sem medição controlada. |
| 3 | Identidade | Implementada | DebloatCore na interface, empacotamento e apresentação em inglês. O app abre em inglês e permite escolher pt-BR em Ajustes. Bundle ID, pasta de dados, identificadores de perfis e comandos antigos preservados. |
| 4 | Estudo das referências | Parcial | 14 espelhos Git e leitura seletiva de código e licenças na pesquisa privada. Revisão integral de histórico, releases, issues e dependências pendente. |
| 5 | Integração rastreável | Parcial | Operações Swift próprias, registro de referência e propostas no painel privado. Matriz por funcionalidade e validação de reaproveitamento completas pendentes. |
| 6 | Pesquisa macOS | Parcial | Mach, libproc, IOKit, CoreGraphics, SystemConfiguration e Security foram compilados. O footprint do WindowServer ficou indisponível no ensaio por processo. |
| 7 | Stack nativa | Implementada | Alvos SwiftPM, SwiftUI e AppKit compilados e ligados em macOS ARM64. Bundle de recursos e ambos os comandos da CLI verificados. |
| 8 | Deep Memory | Parcial | `MemoryProbe`, `ProcessProbe`, amostras, pressão, swap e agrupamento. Tendências por PID, limites, alertas e encerramento pendentes. |
| 9 | Deep Debloat | Parcial | 307 rótulos com filtros de disponibilidade e motivo já na lista. Seleção em lote inclui apenas operações elegíveis na prévia. Validação de execução e restauração real continua por build. |
| 10 | Apple Intelligence e mobileconfig | Parcial | Seleção de 14 recursos, XML exportado e validado estruturalmente, com orientação sobre versões, MDM e supervisão. Faltam efeito por canal, inventário, remoção e DDM. |
| 11 | WindowServer e gráficos | Parcial | `GraphicsProbe` e `GraphicsView` exibem medições acessíveis e modos de monitor. Faltam tendências, carga gráfica, captura e testes de ajustes visuais. |
| 12 | CPU, GPU e scheduler | Parcial | `CPUProbe` e `CPUUsageTracker` medem uso e sondam threads e wakeups. Faltam GPU, histórico, políticas e validação nativa. |
| 13 | Developer Engine | Parcial | `WorkloadClassifier` e `WorkloadView` listam executáveis, CPU, footprint e PID pai. Faltam sessão MCP, portas, tendências e análise de workspace. |
| 14 | Browser Engine | Parcial | `WorkloadView` classifica navegadores e auxiliares por bundle. WebKit sem dono identificado aparece separado. Faltam extensões e análise de tendências e sessões. |
| 15 | Persistência | Parcial | `PersistenceProbe` inventaria plists launchd e verifica uma assinatura local sob demanda. Faltam Login Items, extensões, diferenças entre auditorias e histórico. |
| 16 | Desinstalador | Parcial | Apps de terceiros, fechados, do usuário e no mesmo volume podem ser movidos para quarentena e restaurados pelo Histórico. Os dados associados ficam no lugar. |
| 17 | Limpeza | Parcial | O seletor de cache no painel e a prévia cancelável percorrem diretórios sem seguir links e retêm os 100 maiores arquivos. Faltam categorias ampliadas, ações seletivas e medida de espaço recuperado. |
| 18 | APFS e armazenamento | Parcial | Painel do disco de inicialização, outros volumes, capacidade, espaço e snapshots locais do Time Machine. Faltam diagnóstico de SSD, inventário APFS ampliado e histórico de escrita. |
| 19 | Spotlight | Parcial | Inventário de indexação por volume e de processos identificáveis. Exclusões, reconstrução, testes nativos e histórico pendentes. |
| 20 | Energia e térmica | Parcial | `PowerProbe` lê bateria, ciclos, estado térmico e asserções. Faltam histórico, wakeups, diagnóstico de throttling e perfis. |
| 21 | Rede | Parcial | `NetworkProbe` lê interfaces, configuração DNS e proxy. Faltam Wi‑Fi detalhado, tráfego, portas e medições ativas de latência e perda. |
| 22 | Privacidade e segurança | Parcial | Leituras de SIP, FileVault e Gatekeeper, assinatura local e ajustes tipados. Inventário de permissões e auditoria completa pendentes. |
| 23 | Saúde do sistema | Parcial | Sinais locais de memória, energia e armazenamento junto do resumo de metadados sobre relatórios recentes. Falta diagnosticar recorrência, causas, inicialização e eventos após atualização. |
| 24 | Otimização inteligente | Parcial | Diagnóstico e otimização em telas separadas, com medições, recomendações e prévia por perfil. A opção Padrão do sistema leva à reversão dos ajustes registrados. Falta comparação de benefício. |
| 25 | Profile Studio | Parcial | 13 perfis, edição, comparação, importação, exportação e backups locais com restauração de versões. Faltam combinação e proteções por app. |
| 26 | Laboratório | Implementada | Laboratório em leitura com versão Darwin, build, hardware, memória virtual, tamanho de página e proteções do macOS. Benchmarks continuam em módulo próprio. |
| 27 | Benchmarks | Parcial | `ObservationRun` e `BenchmarkView` registram janela local, pausas, swap, pressão e consumo do app. CPU/GPU/SSD sintéticos, histórico persistente e cenário M4 Pro ainda pendentes. |
| 28 | Conflitos e compatibilidade | Parcial | `ConflictDetector`, `OperationPlanner` e validação por versão. Operações de alto risco seguem bloqueadas em builds não validados. Falta matriz de macOS e dependências abrangentes. |
| 29 | Recovery Center | Parcial | Diário, bloqueio, rollback, recuperação e cancelamento exercitados com backend em memória e arquivos temporários. Faltam cenários de permissão e recuperação com o backend real em ambiente isolado. |
| 30 | Arquitetura e catálogo | Implementada | Alvos separados, catálogo versionado, `SystemOperation`, planejamento, backend, validação e diário. |
| 31 | Helper administrativo | Ausente | O backend recusa operações administrativas. `SMAppService`, XPC, assinatura do cliente e testes permanecem pendentes. |
| 32 | Interface e UX | Parcial | Navegação nativa, Apple Intelligence com geração de perfil no mesmo módulo, aparência e tela inicial selecionáveis, idioma configurável e busca por módulo. Falta verificação completa de VoiceOver. |
| 33 | Dashboard | Parcial | Dashboard aberto no build com leituras de memória, CPU, energia e armazenamento. Faltam GPU e verificação abrangente de acessibilidade. |
| 34 | Atualizações do app | Parcial | Consulta manual de releases estáveis no GitHub, comparação de versões e link para releases. Faltam download, atualização automática, assinatura e verificação de pacote. |
| 35 | Contratos de acompanhamento | Implementada | Arquivos públicos de status e compatibilidade. Registro e painel ficam no repositório privado e seguem a regra do proprietário. |
| 36 | Identidade, licença e pesquisa | Parcial | Tela Sobre e identidade própria. Evidências de licenças permanecem privadas. A licença final de distribuição ainda precisa de definição. |
| 37 | Consumo do produto | Parcial | Coleta de baixa frequência com eventos de pressão e pausa em segundo plano; captura local do footprint e CPU. Uma leitura externa de 60 s com o app em segundo plano registrou pico de 104,99 MiB e CPU média de 0,023% de um núcleo. Falta medir a janela ativa em carga controlada. |
| 38 | GitHub e distribuição | Parcial | App arm64, DMG e SHA-256 gerados e verificados. Developer ID e notarização pendentes. |
| 39 | Testes | Parcial | 63 corpos de teste do núcleo passaram em executor isolado no Mac. A suíte XCTest exige Xcode completo. Faltam testes completos de UI, permissões e helper. |
| 40 | Etapas | Parcial | Rebrand, build ARM64, correção da prévia de cache e empacotamento local concluídos. Etapas de módulos e medição controlada continuam abertas. |
| 41 | Trabalho direto | Implementada | Mudanças verificáveis nos dois repositórios e testes locais de simulação, com commits em branches de revisão. |
| 42 | Critérios finais | Parcial | Artefatos de validação local gerados. Validação por versão, assinatura de distribuição, desempenho e lacunas funcionais continuam abertas. |

A matriz tem 6 seções implementadas, 35 parciais e 1 ausente. O próximo marco é executar XCTest com Xcode completo, validar o Recovery Center em ambiente isolado e medir o cenário controlado de multitarefa. A integração privilegiada depende de assinatura e recuperação verificadas. [Comandos e roteiro de validação](VALIDACAO.md)
