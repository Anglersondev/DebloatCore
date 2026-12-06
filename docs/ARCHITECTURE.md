# Arquitetura

```
DebloatCoreApp (SwiftUI)  ─┐
debloatcore (CLI)      ─┼─► MacVeyraSystem (sondas + backend real) ─► MacVeyraCore
                        └──────────────────────────────────────────►  (sem UI, testável)
```

Os produtos SwiftPM legados `MacVeyraApp` e `macveyra` apontam para os mesmos alvos.
O bundle identifier e a pasta `~/Library/Application Support/MacVeyra` mantêm a identidade
persistente do app, do diário, da quarentena e dos perfis locais. Os identificadores
e UUIDs determinísticos de mobileconfig continuam no namespace original.

## MacVeyraCore

| Pasta | Responsabilidade |
| --- | --- |
| `Identity` | Nome, bundle, versão e caminhos centralizados. |
| `Catalog` | Catálogo versionado em JSON (`Resources/`): serviços launchd, categorias, ajustes e recursos de IA. Validado ao carregar. |
| `Operations` | `SystemOperation`: lista fechada de ações tipadas. `PreferenceValue` distingue inexistente, falso e personalizado. |
| `Safety` | `OperationValidator` (rótulos, domínios, chaves, valores), `PathPolicy` (raízes permitidas, áreas protegidas, links simbólicos, `..`), `ProtectedServices`. |
| `Compatibility` | `MacOSVersion` e regras por versão. |
| `Planning` | `OperationPlanner`: lê o estado atual, pula o que já está aplicado, bloqueia o que é inválido, protegido, inexistente, dependente de SIP, sem privilégio, incompatível ou conflitante. |
| `Execution` | `SystemBackend` (fronteira com o sistema), `InMemoryBackend` (simulação e testes) e `OperationExecutor` (aplica, verifica, desfaz). |
| `Recovery` | `TransactionJournal` com gravação antecipada, `PriorState`, inversas e detecção de transações interrompidas. |
| `MobileConfig` | Gerador determinístico (UUID v5) e validador de perfis de configuração. |
| `Profiles` | Perfis em JSON versionado, perfis embutidos, importação estrita, compilação para operações e mobileconfig. |
| `Conflicts` | Duplicados, contradições, dependências de recursos protegidos, itens obsoletos, alterações de outras ferramentas. |
| `Recommendations` | Regras sobre medições locais; cada texto cita a medição que disparou a regra. |

## Fluxo de otimização

Analisar → Identificar → Recomendar → Simular (`OperationPlanner`) → Autorizar (prévia na UI) → Aplicar (`OperationExecutor`) → Verificar (releitura) → Comparar (histórico) → Restaurar (`restore`).

## Privilégios

O app nunca roda como root. Operações em `system` (LaunchDaemons, `/Library/Preferences`) exigem um helper XPC instalado por `SMAppService`, que validará a assinatura do cliente e repetirá a validação de cada operação. Até ele existir, essas operações aparecem bloqueadas na prévia.
