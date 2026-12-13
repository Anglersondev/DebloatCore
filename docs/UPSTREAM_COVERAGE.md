# Cobertura dos projetos de referência no DebloatCore

Revisão de 8 de dezembro de 2026, atualizada depois de trazer as funções dos 14 projetos para a branch `claude/correcoes-revisao`. As seções de detalhe abaixo descrevem a situação antes dessa leva; a tabela de resumo é a atual.

Legenda: **Usado** = já está no DebloatCore · **Parcial** = existe, mas falta parte · **Falta** = não existe ainda · **Não trazer** = recusado por segurança.

Desde 13 de dezembro de 2026 o DebloatCore dá crédito aos projetos, a pedido do dono: tela Atualizações (cartão Créditos) e seção Credits do README. A lista e a data até onde cada projeto foi revisto ficam em `Sources/MacVeyraCore/Resources/upstreams.json`. O app consulta o GitHub uma vez por dia e mostra o que mudou depois dessa data; atualizar os motores continua sendo uma nova versão, revisada à mão. Ao trazer algo novo, atualize `reviewedAt` do projeto (e `testedMacOS` quando revisar uma versão nova do macOS).

A licença decide *como* algo pode entrar. Projetos MIT podem ter código adaptado com crédito. Nos GPL, AGPL, Commons Clause ou sem licença, só a ideia pode ser reimplementada do zero, sem copiar código.

## Revisar e publicar a próxima build

1. Em **Atualizações → Novidades das fontes**, clique em **Verificar agora** e depois em **Copiar para revisão**. O resumo reúne os projetos que mudaram, os links e as datas da última revisão e da mudança mais recente.
2. Confira os commits e as releases. Se o resumo indicar mais commits, abra o histórico no GitHub antes de avançar a data. Registre no changelog as mudanças que entraram no DebloatCore. Em `Sources/MacVeyraCore/Resources/upstreams.json`, avance o `reviewedAt` de cada projeto até a última mudança conferida, inclusive quando a decisão for manter a implementação atual. Use o horário UTC do resumo e deixe as fontes que ainda aguardam avaliação na data anterior.
3. Atualize `build` e aumente `updateSequence` em `Sources/MacVeyraCore/Identity/AppIdentity.swift`. Compile, verifique o instalador e publique no GitHub usando a tag `v<versão>-build<updateSequence>`. A tag `v1.0-build10` identifica o instalador 1.0 build 1 e mantém a atualização visível para instalações anteriores.
4. Na build publicada, confira **Atualizações**. A versão deve indicar a build mais recente. A seção **Créditos** mostra a data registrada para cada fonte, e as novidades posteriores aparecem na próxima consulta.

## Revisão de 13 de dezembro de 2026

| Projeto | Decisão |
| --- | --- |
| [RemoveMacAI](https://github.com/omlahore/RemoveMacAI/releases/tag/v1.3.4) | A URL revisada foi incorporada à exportação experimental. As mudanças de checkout e planos dizem respeito ao serviço Pro do projeto original. |
| [mac-os-debloat](https://github.com/OleksandrKrupko/mac-os-debloat/releases/tag/v0.14.1) | Confirmado que o perfil Equilibrado já preserva os dois serviços envolvidos no caso de CPU alta da Siri. |
| [Mole](https://github.com/tw93/Mole/releases/tag/V1.77.0) | Implementação própria para preservar caches com sockets, conferir apps abertos antes de excluir e contar hard links dentro de um item. |
| [pared](https://github.com/4evy/pared/commits/master/) | A revisão da compatibilidade do bloqueio com atualizações do macOS serviu de referência para a correção. O DebloatCore mantém o próprio editor de perfis. |
| [PureMac](https://github.com/momenbasel/PureMac/commits/) | A atividade revisada atualizou o gráfico de estrelas. |
| [ProfileManifests](https://github.com/ProfileManifests/ProfileManifests/pull/991) | Mudanças no manifesto e nos índices do Jamf Setup Manager 1.5. Os perfis de Apple Intelligence usam outros payloads. |
| [Desolarium](https://github.com/ut0mt8/Desolarium/commits/) | O material revisado descreve a técnica de personalização do Liquid Glass. O DebloatCore usa os ajustes oferecidos pelo macOS. |
| [macos-debloater](https://github.com/blessed0x/macos-debloater/commits/) | Revisado o commit inicial. Os ajustes de repouso já estão documentados na seção Energia do DebloatCore. |

Leftovers, machete, Pearcleaner, KnockKnock, privacy.sexy, AppWrangler e GreenRAM estavam sem atividade nova desde suas revisões registradas.

## Resumo

| Projeto | Licença | Situação | Uso no DebloatCore |
| --- | --- | --- | --- |
| mac-os-debloat | MIT | Usado | Catálogo dos 307 serviços, presets e reaplicar no login (agente do usuário, sem root) |
| RemoveMacAI | MIT | Usado | 40 ajustes, recursos de IA, perfil .mobileconfig, remoção de modelos (experimental), itens de segundo plano |
| PureMac | MIT | Usado | Limpeza, caches de dev, órfãos, duplicados e arquivos grandes |
| leftovers | MIT | Usado | Sessões de agentes, MCP repetidos, prováveis vazamentos (código adaptado com crédito). Fora: watchdog do fseventsd (exige helper) |
| machete | MIT | Usado | Desligar extensões (PluginKit) com restauração. Fora: remover arquivos do sistema com SIP desligado |
| Mole | GPL-3.0 | Usado (ideias) | Analisador de disco e manutenção sem senha, reimplementados |
| Pearcleaner | Apache + Commons Clause | Usado (ideias) | Órfãos, Homebrew, recibos .pkg. Fora: lipo (quebra a assinatura) |
| KnockKnock | GPL-3.0 | Usado (ideias) | Itens de terceiros, atualizadores, extensões e 11 categorias de inicialização. Fora: VirusTotal (enviaria dados) |
| privacy.sexy | AGPL-3.0 | Parcial | Ajustes de privacidade vindos do RemoveMacAI. Catálogo próprio não usado (AGPL) |
| AppWrangler | GPL-2.0 | Usado (ideias) | Núcleos de eficiência e congelar apps, reimplementados. Fora: limite de CPU por ciclos de SIGSTOP |
| GreenRAM | Sem licença | Usado (ideias) | Fechar apps esquecidos com lista de exceções. Fora: barra de menus |
| Desolarium | Sem licença | Não trazer | Exige injetar código com SIP desligado. Há um card com as opções da Apple |
| ProfileManifests | Sem licença | Usado (consulta) | Chaves de IA e 3 restrições novas conferidas nos manifestos |
| macos-debloater | Sem licença | Usado (ideias) | Ajustes de repouso do pmset (comando para colar, pede senha). Fora: térmico, swap, lowpri, buffers de rede |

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
