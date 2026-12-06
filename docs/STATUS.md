# Estado real do desenvolvimento

Atualizado em 2026-12-06. Este documento separa o que está implementado do que falta, conforme as etapas 1 a 8 da especificação.

> Compilação e testes: o código desta versão foi escrito em ambiente sem toolchain Swift para macOS. A compilação e os testes acontecem no lado do desenvolvedor (Codex/GitHub). Nenhum resultado de teste está declarado aqui como executado até essa verificação.

| Etapa | Situação |
| --- | --- |
| 1. Ambiente, pesquisa e licenças | Concluída. Estudo e rastreamento das referências externas ficam fora deste repositório. Nenhum código de terceiros incluído. |
| 2. Arquitetura, catálogo, compatibilidade, segurança e recuperação | Implementada: `MacVeyraCore` (operações tipadas, `PathPolicy`, validador, catálogo versionado, compatibilidade, planejador idempotente, executor com verificação, diário write-ahead, restauração, quarentena). |
| 3. Diagnóstico de memória, processos, CPU, energia e sistema | Parcial: memória (Mach), pressão (eventos), processos (libproc), CPU por núcleo, energia/bateria (IOKit), armazenamento, segurança, launchd, recomendações. Faltam: Spotlight, saúde do sistema (crash/panic), rede, gráficos/WindowServer dedicado. |
| 4. Deep Debloat, Apple Intelligence e MobileConfig Studio | Parcial: catálogo e simulação de serviços, aplicação no domínio do usuário, gerador e validador de mobileconfig. Faltam: helper privilegiado (LaunchDaemons), detecção de perfis instalados, remoção física de modelos de IA, detecção de mudanças após atualização do macOS. |
| 5. Limpeza, persistência, desenvolvedor e perfis | Parcial: perfis completos (13, edição, importação, exportação, comparação, conflitos). Faltam: limpeza, desinstalador, auditoria de persistência, Developer Engine, Browser Engine. |
| 6. Interface | Parcial: 14 módulos funcionais; os demais exibem estado de desenvolvimento. |
| 7. Benchmarks, histórico, atualizações e documentação | Parcial: histórico e restauração completos. Faltam: benchmarks e verificador de atualizações. |
| 8. Auditoria, testes e build final | Pendente da compilação no Mac/Codex. |

## Próximas tarefas

1. Validar a compilação e os testes (`swift build`, `swift test`) e corrigir o que o compilador apontar.
2. Helper privilegiado via `SMAppService` + XPC com validação de assinatura do cliente.
3. Spotlight, saúde do sistema, rede e WindowServer.
4. Limpeza com simulação, desinstalador com quarentena e auditoria de persistência.
5. Benchmarks reproduzíveis e medição do consumo do próprio app.
