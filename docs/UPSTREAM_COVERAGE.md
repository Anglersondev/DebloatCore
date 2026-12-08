# Cobertura dos 14 projetos de referência no DebloatCore

Revisão de 8 de dezembro de 2026, feita sobre a branch `claude/correcoes-revisao` (main 1.0.0 + correções) e os clones em `Research/upstreams`.

Legenda: **Usado** = já está no DebloatCore · **Parcial** = existe, mas falta parte · **Falta** = não existe ainda · **Não trazer** = recusado por segurança.

A licença decide *como* algo pode entrar. Projetos MIT podem ter código adaptado com crédito. Nos GPL, AGPL, Commons Clause ou sem licença, só a ideia pode ser reimplementada do zero, sem copiar código.

## Resumo

| Projeto | Licença | Situação | Uso no DebloatCore |
| --- | --- | --- | --- |
| mac-os-debloat | MIT | Usado | Catálogo dos 307 serviços e presets |
| RemoveMacAI | MIT | Parcial | 37 ajustes, recursos de IA e perfil .mobileconfig. Faltam remoção de modelos, itens de segundo plano e reaplicar após atualização |
| PureMac | MIT | Parcial | Limpeza básica. Faltam órfãos, duplicados, arquivos grandes e caches de dev |
| leftovers | MIT | Parcial | Agrupamento por app. Faltam sessões de agentes, MCP, vazamentos, Docker, modelos de IA |
| machete | MIT | Parcial | Ideia de simulação. Faltam PluginKit, benchmarks de memória e ajustes extras |
| Mole | GPL-3.0 | Parcial | Limpeza e desinstalação. Faltam analisador de disco e manutenção |
| Pearcleaner | Apache + Commons Clause | Parcial | Desinstalador. Faltam busca de órfãos, Homebrew e pacotes .pkg |
| KnockKnock | GPL-3.0 | Parcial | Inventário de plists launchd. Faltam login items, extensões e outras 12 categorias |
| privacy.sexy | AGPL-3.0 | Parcial | Ajustes de privacidade vindos do RemoveMacAI. Catálogo próprio não usado |
| AppWrangler | GPL-2.0 | Falta | Limite de CPU, núcleos de eficiência, congelar apps |
| GreenRAM | Sem licença | Falta | Fechar apps ociosos, lista branca, barra de menus |
| Desolarium | Sem licença | Falta | Reduzir Liquid Glass por app |
| ProfileManifests | Sem licença | Parcial | Só as chaves de IA. Faltam os demais payloads e a validação |
| macos-debloater | Sem licença | Falta | pmset, sysctl, Spotlight |

## Detalhe por projeto

### mac-os-debloat (MIT)
- Usado: catálogo de 307 serviços com marcação de SIP, presets telemetry/balanced, desativação por domínio correto, restauração.
- Falta: **manter desativado após reiniciar** com o SIP ligado (o upstream instala um daemon de boot que reaplica; o DebloatCore não tem, então parte do perfil aplicado volta após reiniciar); status de "desativado mas rodando mesmo assim"; Spotlight.

### RemoveMacAI (MIT)
- Usado: os 14 recursos de Apple Intelligence via perfil, Privacidade, Incômodos, Apps da Apple, Finder, Dock e janelas, Digitação (37 ajustes), presets Recomendado e Privacidade máxima.
- Falta: **remover os modelos de IA já baixados** e bloquear novos downloads (o DebloatCore só tem a chave no perfil); **itens de segundo plano** de terceiros (atualizadores do Google etc.) desligados um a um; reaplicar ajustes que uma atualização do macOS desfez; limpeza de instaladores antigos do macOS, vídeos de papel de parede aéreo, atualizações de iPhone/iPad, suporte de dispositivos do Xcode e simuladores indisponíveis.

### PureMac (MIT)
- Usado: caches de usuário, registros, DerivedData, npm, pip (na nova Limpeza).
- Falta: **arquivos órfãos de apps já apagados**, **duplicados por conteúdo**, **arquivos grandes e antigos**, Lixeiras, anexos do Mail, caches de Homebrew, yarn, pnpm, Bun, uv, Poetry, CocoaPods, SwiftPM, Gradle, Cargo, Go, Docker, Ollama e LM Studio.

### leftovers (MIT)
- Usado: soma de processos auxiliares por app (agora com as abas WebKit).
- Falta: **"prováveis vazamentos"** com motivo em linguagem simples e botão Encerrar; **memória por sessão de agente** (Claude Code, Codex, Gemini CLI, Cursor) e servidores MCP abandonados; worktrees do git já mescladas; node_modules antigos; modelos de IA (Ollama, Hugging Face, LM Studio); Docker; vigia do fseventsd; aviso de disco cheio.

### machete (MIT)
- Usado: conceito de prévia antes de aplicar.
- Falta: suprimir extensões via PluginKit; benchmark de memória (membench); parte dos 116 ajustes de preferência e 171 serviços que não estão no catálogo do mac-os-debloat.
- Não trazer: apagar arquivos do volume selado do sistema (SSV) e trocar o snapshot de boot.

### Mole (GPL-3.0, só ideias)
- Usado: limpeza de caches e desinstalação com restos.
- Falta: **analisador de disco** interativo (o que ocupa espaço, pasta por pasta); manutenção (limpar cache DNS, reconstruir QuickLook e ícones); monitor ao vivo de E/S de disco e rede.

### Pearcleaner (Commons Clause, só ideias)
- Usado: desinstalar com arquivos relacionados e proteção de componentes compartilhados (pelo identificador exato).
- Falta: **busca de órfãos**; gerenciador de Homebrew; pacotes .pkg instalados (pkgutil); remover arquitetura Intel de apps universais (lipo); serviços e plugins.

### KnockKnock (GPL-3.0, só ideias)
- Usado: LaunchAgents e LaunchDaemons com assinatura sob demanda.
- Falta: **itens de login** e itens de segundo plano registrados (BTM), extensões de sistema e kexts, extensões de navegador, plugins de autorização, importadores do Spotlight, plugins do QuickLook, cron, periodic, scripts de login; comparação entre auditorias.

### privacy.sexy (AGPL-3.0, só ideias)
- Usado: os ajustes de privacidade equivalentes vindos do RemoveMacAI.
- Falta: revisar o catálogo de privacidade do macOS deles para achar ajustes que não estão nos 37 atuais (reimplementar só os que tiverem efeito confirmado).

### AppWrangler (GPL-2.0, só ideias)
- Falta: **mandar apps em segundo plano para os núcleos de eficiência** (prioridade de segundo plano, API pública `setpriority`/`taskpolicy`); **congelar apps ociosos** quando a memória aperta; limite de CPU por app; regras por condição (só na bateria). É o recurso que mais ajuda o cenário de multitarefa pesada.

### GreenRAM (sem licença, só ideias)
- Falta: **fechar sozinho apps esquecidos** depois de um tempo em segundo plano, com lista branca; ícone na barra de menus com RAM e swap; mapa de memória em blocos; encerrar processos filhos ociosos (servidores de linguagem, MCP) sem fechar o app.

### Desolarium (sem licença, só ideias)
- Falta: reduzir o Liquid Glass app por app (flag interna, experimental, vale só após reabrir o app).

### ProfileManifests (sem licença, consulta)
- Usado: chaves de restrição de IA.
- Falta: usar os manifestos como referência de tipos e versões para validar o .mobileconfig e oferecer outros payloads (ex.: restrições de privacidade e de atualização) no MobileConfig Studio.

### macos-debloater (sem licença, só ideias)
- Falta: hibernação (`hibernatemode`, opt-in) e ajustes de energia via `pmset` com o componente administrativo; exclusões do Spotlight.
- Não trazer: desligar thermalmonitord, FileVault, swap ou compressão de memória, mexer em buffers de rede, `debug.lowpri_throttle_enabled`.

## O que vale trazer primeiro

1. **Manter o perfil após reiniciar** (mac-os-debloat): sem isso, parte do que você aplica volta no boot. Exige o componente administrativo.
2. **Núcleos de eficiência e congelar apps ociosos** (ideias do AppWrangler e GreenRAM): maior ganho real para Codex, Claude, Canva e navegador abertos juntos.
3. **Prováveis vazamentos e sessões de agentes/MCP** (leftovers, MIT): mostra o que está crescendo e deixa encerrar com um clique.
4. **Remover modelos de IA baixados** (RemoveMacAI, MIT): libera vários GB.
5. **Itens de login e de segundo plano** (RemoveMacAI e KnockKnock): desligar atualizadores de terceiros.
6. **Órfãos, duplicados, arquivos grandes e caches de dev** (PureMac, MIT) e **analisador de disco** (ideia do Mole).
