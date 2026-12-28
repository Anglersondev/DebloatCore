"""Textos do site do DebloatCore, em inglês e português. Usado por build_site.py."""

UI = {
    "en": {
        "code": "en", "name": "English", "menu": "Guides", "faq": "Questions and answers", "guides": "Mac guides",
        "download": "Download DebloatCore {version}", "notes": "Release notes and checksums", "get": "Get DebloatCore",
        "req": "Free. Apple silicon (M1 or later), macOS 14 Sonoma or later. English and Brazilian Portuguese.",
        "updated": "Updated December 28, 2026",
        "footer": 'DebloatCore is developed by <a href="https://anglerson.com.br/">Anglerson</a>. '
                  '<a href="https://github.com/Anglersondev/DebloatCore">Source code and releases on GitHub</a>.',
        "trademark": "Apple, macOS, Siri and Apple Intelligence are trademarks of Apple Inc. DebloatCore isn't affiliated with Apple.",
    },
    "pt": {
        "code": "pt-BR", "name": "Português", "menu": "Guias", "faq": "Perguntas e respostas", "guides": "Guias para Mac",
        "download": "Baixar o DebloatCore {version}", "notes": "Novidades e verificação do arquivo", "get": "Baixe o DebloatCore",
        "req": "Grátis. Mac com chip Apple (M1 ou mais novo) e macOS 14 Sonoma ou mais novo. Em português e inglês.",
        "updated": "Atualizado em 28 de dezembro de 2026",
        "footer": 'O DebloatCore é desenvolvido por <a href="https://anglerson.com.br/">Anglerson</a>. '
                  '<a href="https://github.com/Anglersondev/DebloatCore">Código e versões no GitHub</a>.',
        "trademark": "Apple, macOS, Siri e Apple Intelligence são marcas da Apple Inc. O DebloatCore não tem ligação com a Apple.",
    },
}

HOME = {
    "en": {
        "title": "DebloatCore: Free Mac Cleaner, Uninstaller and macOS Debloat Tool",
        "description": "DebloatCore is a free Mac app that cleans caches, finds large and duplicate files, uninstalls apps, "
                       "disables optional macOS background services and builds profiles to restrict Apple Intelligence.",
        "h1": "Free Mac cleaner and macOS debloat tool",
        "lead": "DebloatCore frees up disk space, uninstalls apps with their leftovers, turns off background services you don't use "
                "and restricts Apple Intelligence. You see every system change before it happens.",
        "body": """
<img class="shot" src="{img}dashboard.webp" width="1220" height="770" alt="DebloatCore Dashboard on macOS 27.3 showing memory, CPU, disk and battery" fetchpriority="high">
<h2>What DebloatCore does</h2>
<div class="table"><table>
<thead><tr><th scope="col">Task</th><th scope="col">What you get</th></tr></thead>
<tbody>
<tr><th scope="row">Clean your Mac</th><td>App caches, old logs, Xcode builds, simulator, npm, pip, pnpm, Bun, Gradle, Cargo and Go caches, old iPhone updates and leftover macOS installers. Caches of open apps are kept.</td></tr>
<tr><th scope="row">Find large and duplicate files</th><td>Files over 500 MB and copies compared by content. At least one copy always stays.</td></tr>
<tr><th scope="row">Uninstall apps</th><td>The app plus its preferences, caches and containers. Also Homebrew packages and leftovers from apps you already deleted.</td></tr>
<tr><th scope="row">Disable background services</th><td>A catalog of 307 macOS services in 26 categories, each with a risk level, plain descriptions for 145 of them and 13 profiles.</td></tr>
<tr><th scope="row">Restrict Apple Intelligence</th><td>A configuration profile built on your Mac, plus a list of the AI models already downloaded.</td></tr>
<tr><th scope="row">Watch performance</th><td>Memory pressure, swap, CPU, battery and likely memory leaks. You can freeze an app or have forgotten apps quit on their own.</td></tr>
<tr><th scope="row">Measure RAM savings</th><td>Memory used without and with the debloat, with a warning when the difference is too small to count.</td></tr>
</tbody></table></div>
<h2>How changes are undone</h2>
<p>DebloatCore records the previous state of every service or setting before changing it. <strong>History and restore</strong> puts it back. You can also go back to macOS defaults without a backup. Uninstalled apps go to a quarantine folder or to the Trash, and personal files go to the Trash. Cache cleanup is the exception: caches are deleted for good, because apps recreate them.</p>
<p>The app never turns off System Integrity Protection and blocks changes to the services that handle security, power, backup and search. Commands that need an administrator password are shown for you to copy.</p>
<img class="shot" src="{img}deep-debloat.webp" width="1220" height="770" alt="List of macOS background services in DebloatCore with descriptions and risk levels" loading="lazy">
<h2>What it doesn't do</h2>
<p>DebloatCore doesn't scan for malware and doesn't run on Intel Macs. It is ad hoc signed and not notarized by Apple, so macOS may ask you to confirm the first time you open it. <a href="https://support.apple.com/en-us/102445">Apple explains how to open an app like this</a>.</p>
""",
    },
    "pt": {
        "title": "DebloatCore: limpador de Mac grátis, desinstalador e debloat do macOS",
        "description": "O DebloatCore é um app grátis para Mac que limpa caches, acha arquivos grandes e duplicados, desinstala apps, "
                       "desliga serviços opcionais do macOS e cria perfis para restringir a Apple Intelligence.",
        "h1": "Limpador de Mac grátis e debloat do macOS",
        "lead": "O DebloatCore libera espaço, desinstala apps com as sobras, desliga serviços em segundo plano que você não usa e "
                "restringe a Apple Intelligence. Você vê cada mudança no sistema antes de ela acontecer.",
        "body": """
<img class="shot" src="{img}dashboard.webp" width="1220" height="770" alt="Tela inicial do DebloatCore no macOS 27.3 com memória, CPU, disco e bateria" fetchpriority="high">
<h2>O que o DebloatCore faz</h2>
<div class="table"><table>
<thead><tr><th scope="col">Tarefa</th><th scope="col">O que você tem</th></tr></thead>
<tbody>
<tr><th scope="row">Limpar o Mac</th><td>Cache dos apps, registros antigos, compilações do Xcode, simuladores, npm, pip, pnpm, Bun, Gradle, Cargo e Go, atualizações antigas de iPhone e instaladores do macOS. O cache de apps abertos fica.</td></tr>
<tr><th scope="row">Achar arquivos grandes e duplicados</th><td>Arquivos com mais de 500 MB e cópias comparadas pelo conteúdo. Pelo menos uma cópia sempre fica.</td></tr>
<tr><th scope="row">Desinstalar apps</th><td>O app com preferências, caches e dados. Também pacotes do Homebrew e sobras de apps que você já apagou.</td></tr>
<tr><th scope="row">Desligar serviços em segundo plano</th><td>Catálogo com 307 serviços do macOS em 26 categorias, com nível de risco, descrição simples em 145 deles e 13 perfis.</td></tr>
<tr><th scope="row">Restringir a Apple Intelligence</th><td>Um perfil de configuração criado no próprio Mac e a lista dos modelos de IA já baixados.</td></tr>
<tr><th scope="row">Acompanhar o desempenho</th><td>Pressão de memória, swap, CPU, bateria e prováveis vazamentos. Dá para congelar um app ou fechar sozinho os esquecidos.</td></tr>
<tr><th scope="row">Medir a economia de RAM</th><td>Memória usada sem e com o debloat, com aviso quando a diferença é pequena demais para contar.</td></tr>
</tbody></table></div>
<h2>Como desfazer uma mudança</h2>
<p>O DebloatCore anota como cada serviço ou ajuste estava antes de mexer nele. O <strong>Histórico e restauração</strong> coloca de volta. Também dá para voltar ao padrão do macOS sem backup. Apps desinstalados vão para uma quarentena ou para a Lixeira, e arquivos pessoais vão para a Lixeira. A exceção é a limpeza de cache: ela apaga de vez, porque os apps recriam esses arquivos.</p>
<p>O app nunca desliga a Proteção da Integridade do Sistema (SIP) e bloqueia mudanças nos serviços de segurança, energia, backup e busca. Comandos que pedem senha de administrador aparecem para você copiar.</p>
<img class="shot" src="{img}deep-debloat.webp" width="1220" height="770" alt="Lista de serviços em segundo plano do macOS no DebloatCore, com descrição e nível de risco" loading="lazy">
<h2>O que ele não faz</h2>
<p>O DebloatCore não procura vírus e não funciona em Mac com processador Intel. A assinatura é local e ele não passou pela notarização da Apple, então o macOS pode pedir confirmação na primeira abertura. <a href="https://support.apple.com/pt-br/102445">A Apple explica como abrir um app assim</a>.</p>
""",
    },
}

FAQ = {
    "en": [
        ("Is DebloatCore free?", "Yes. DebloatCore is free, needs no account and has no paid version. Donations are optional."),
        ("Which Macs does it support?", "Macs with Apple silicon (M1 or later) running macOS 14 Sonoma or later. Version {version} was checked on macOS 27.3. Intel Macs aren't supported."),
        ("Is it safe to debloat macOS?", "It is reasonably safe if you only turn off optional services and can undo it. DebloatCore blocks critical services, shows a preview and keeps a history. Start with the Safe or Balanced profile, and keep a Time Machine backup."),
        ("Is DebloatCore an alternative to CleanMyMac?", "For cleaning caches, finding large files, uninstalling apps and managing background items, yes. It doesn't include a malware scanner, and it adds macOS service control and Apple Intelligence profiles."),
        ("Does DebloatCore collect data?", "No. It sends no telemetry. The optional update check reads public project information from GitHub."),
        ("How do I remove DebloatCore?", "If you turned off services, restore them in History and restore first. Then turn off the login check, if you enabled it, and move the app to the Trash."),
    ],
    "pt": [
        ("O DebloatCore é grátis?", "Sim. O DebloatCore é grátis, não pede cadastro e não tem versão paga. Doações são opcionais."),
        ("Em quais Macs ele funciona?", "Em Macs com chip Apple (M1 ou mais novo) e macOS 14 Sonoma ou mais novo. A versão {version} foi conferida no macOS 27.3. Macs com Intel não são compatíveis."),
        ("É seguro fazer debloat do macOS?", "É razoavelmente seguro se você desligar só serviços opcionais e puder desfazer. O DebloatCore bloqueia os serviços críticos, mostra uma prévia e guarda o histórico. Comece pelo perfil Seguro ou Equilibrado e tenha um backup do Time Machine."),
        ("O DebloatCore é uma alternativa ao CleanMyMac?", "Para limpar cache, achar arquivos grandes, desinstalar apps e cuidar dos itens em segundo plano, sim. Ele não tem antivírus, e traz o controle dos serviços do macOS e os perfis da Apple Intelligence."),
        ("O DebloatCore coleta dados?", "Não. Ele não envia telemetria. A verificação de atualizações, que é opcional, lê informações públicas do GitHub."),
        ("Como remover o DebloatCore?", "Se você desligou serviços, restaure antes em Histórico e restauração. Depois desligue a conferência ao entrar na conta, se tiver ligado, e mova o app para a Lixeira."),
    ],
}

GUIDES = {
    "ai": {
        "en": {
            "slug": "disable-apple-intelligence-mac", "nav": "Apple Intelligence",
            "title": "How to Disable Apple Intelligence on Mac (macOS 27) | DebloatCore",
            "description": "Turn off Siri AI, summaries and Smart Replies in macOS 27 settings, or restrict Apple Intelligence features with a removable configuration profile.",
            "h1": "How to disable Apple Intelligence on a Mac",
            "teaser": "The settings to turn off in macOS 27, and when a configuration profile helps.",
            "lead": "In macOS 27, Apple's instructions turn features off one by one: Siri in System Settings, then summaries and replies in each app. A configuration profile can restrict several features together.",
            "body": """
<h2>Turn features off in macOS 27</h2>
<p>These are the steps in <a href="https://support.apple.com/guide/mac-help/turn-restrict-access-apple-intelligence-mchlb2e44f94/mac">Apple's Mac User Guide</a>:</p>
<ol>
<li><strong>Siri AI:</strong> open System Settings, click <strong>Siri</strong>, then <strong>Turn Off Siri</strong>. To keep the older version, turn Siri on again and choose <strong>Use Siri Classic</strong>.</li>
<li><strong>Notification summaries:</strong> System Settings › Notifications › Summarize Notifications.</li>
<li><strong>Mail summaries:</strong> Mail › Settings › Viewing, then turn off Summarize Message Previews.</li>
<li><strong>Smart Replies:</strong> Mail › Settings › Composing, then turn off Personalize Smart Replies.</li>
<li><strong>Messages summaries:</strong> Messages › Settings, then turn off Summarize Messages.</li>
</ol>
<h2>Restrict several features with a profile</h2>
<p>macOS reads restrictions from a <code>.mobileconfig</code> file. DebloatCore builds one on your Mac:</p>
<ol>
<li>Open <strong>Apple Intelligence</strong> in DebloatCore.</li>
<li>Select the features to restrict, such as Writing Tools, Genmoji or Image Playground.</li>
<li>Click <strong>Build and validate</strong>, read the warnings and save the file.</li>
<li>Open the file, then install it in System Settings › General › Device Management.</li>
</ol>
<img class="shot" src="{img}apple-intelligence.webp" width="1220" height="770" alt="Apple Intelligence screen in DebloatCore with the features that can be restricted" loading="lazy">
<p class="warn"><strong>Check the result.</strong> Some restrictions only work on Macs supervised by a company or school. Apple also moved newer restrictions to its managed <a href="https://developer.apple.com/documentation/devicemanagement/intelligencesettings">Intelligence Settings</a>. On a personal Mac, a profile can install correctly and still leave a feature on.</p>
<h2>What about the space used by the AI models?</h2>
<p>Apple says its latest models can need up to 14 GB on newer Macs, <a href="https://9to5mac.com/2026/10/05/this-tool-frees-up-apple-intelligence-storage-on-macos-but-think-twice-before-using-it/">as reported by 9to5Mac</a>. DebloatCore lists the downloaded models and can ask macOS to remove them. This part is experimental: macOS decides whether to accept the request and may download the models again.</p>
<h2>How to turn it back on</h2>
<p>Remove the profile in System Settings › General › Device Management. The restrictions that came from it are lifted. Settings you changed by hand need to be turned on again in the same place.</p>
""",
            "faq": [
                ("Is there one switch to turn off Apple Intelligence in macOS 27?", "Apple's current instructions list separate switches for Siri, notifications, Mail, Messages and Journal. A configuration profile can group several restrictions, but some only apply to managed Macs."),
                ("Does turning off Apple Intelligence delete its models?", "Not necessarily. macOS manages the downloads. DebloatCore shows how much space they use and offers an experimental removal request."),
                ("Do I need to turn off System Integrity Protection?", "No. Neither the settings nor the configuration profile need SIP off."),
            ],
        },
        "pt": {
            "slug": "desativar-apple-intelligence-mac", "nav": "Apple Intelligence",
            "title": "Como desativar a Apple Intelligence no Mac (macOS 27) | DebloatCore",
            "description": "Desligue a Siri com IA, os resumos e as respostas inteligentes no macOS 27, ou restrinja a Apple Intelligence com um perfil que dá para remover.",
            "h1": "Como desativar a Apple Intelligence no Mac",
            "teaser": "O que desligar nos ajustes do macOS 27 e quando um perfil de configuração ajuda.",
            "lead": "No macOS 27, a orientação da Apple é desligar recurso por recurso: a Siri nos Ajustes do Sistema e os resumos e respostas em cada app. Um perfil de configuração pode restringir vários de uma vez.",
            "body": """
<h2>Desligue os recursos no macOS 27</h2>
<p>Estes são os passos do <a href="https://support.apple.com/guide/mac-help/turn-restrict-access-apple-intelligence-mchlb2e44f94/mac">Manual do Usuário do Mac, da Apple</a>. Os nomes dos botões podem mudar um pouco na tradução:</p>
<ol>
<li><strong>Siri com IA:</strong> abra Ajustes do Sistema, clique em <strong>Siri</strong> e desative. Para ficar com a versão antiga, ative de novo e escolha a Siri clássica.</li>
<li><strong>Resumo das notificações:</strong> Ajustes do Sistema › Notificações, na opção de resumir notificações.</li>
<li><strong>Resumos no Mail:</strong> Mail › Ajustes › Visualização, na opção de resumir as prévias.</li>
<li><strong>Respostas inteligentes:</strong> Mail › Ajustes › Redação, na opção de personalizar as respostas.</li>
<li><strong>Resumos no Mensagens:</strong> Mensagens › Ajustes, na opção de resumir mensagens.</li>
</ol>
<h2>Restrinja vários recursos com um perfil</h2>
<p>O macOS lê restrições de um arquivo <code>.mobileconfig</code>. O DebloatCore cria esse arquivo no seu Mac:</p>
<ol>
<li>Abra <strong>Apple Intelligence</strong> no DebloatCore.</li>
<li>Marque o que quer restringir, como Ferramentas de Escrita, Genmoji ou Image Playground.</li>
<li>Clique em <strong>Gerar e validar</strong>, leia os avisos e salve o arquivo.</li>
<li>Abra o arquivo e instale em Ajustes do Sistema › Geral › Gerenciamento de Dispositivo.</li>
</ol>
<img class="shot" src="{img}apple-intelligence.webp" width="1220" height="770" alt="Tela Apple Intelligence do DebloatCore com os recursos que podem ser restringidos" loading="lazy">
<p class="warn"><strong>Confira o resultado.</strong> Algumas restrições só valem em Macs supervisionados por uma empresa ou escola. A Apple também levou restrições mais novas para os <a href="https://developer.apple.com/documentation/devicemanagement/intelligencesettings">ajustes gerenciados de inteligência</a>. Num Mac pessoal, o perfil pode instalar certo e mesmo assim deixar um recurso ligado.</p>
<h2>E o espaço que os modelos de IA ocupam?</h2>
<p>A Apple diz que os modelos mais novos podem precisar de até 14 GB nos Macs recentes, <a href="https://9to5mac.com/2026/10/05/this-tool-frees-up-apple-intelligence-storage-on-macos-but-think-twice-before-using-it/">segundo o 9to5Mac</a>. O DebloatCore lista os modelos baixados e pode pedir ao macOS para removê-los. Essa parte é experimental: o macOS decide se aceita e pode baixar de novo.</p>
<h2>Como ligar de novo</h2>
<p>Remova o perfil em Ajustes do Sistema › Geral › Gerenciamento de Dispositivo. As restrições que vieram dele deixam de valer. O que você desligou à mão precisa ser ligado no mesmo lugar.</p>
""",
            "faq": [
                ("Existe um botão único para desligar a Apple Intelligence no macOS 27?", "A orientação atual da Apple lista opções separadas para Siri, notificações, Mail, Mensagens e Diário. Um perfil de configuração junta várias restrições, mas algumas só valem em Macs gerenciados."),
                ("Desligar a Apple Intelligence apaga os modelos?", "Não necessariamente. Quem cuida dos downloads é o macOS. O DebloatCore mostra quanto espaço eles ocupam e oferece um pedido de remoção experimental."),
                ("Preciso desligar a Proteção da Integridade do Sistema (SIP)?", "Não. Nem os ajustes nem o perfil de configuração precisam do SIP desligado."),
            ],
        },
    },
    "debloat": {
        "en": {
            "slug": "debloat-macos", "nav": "Debloat macOS",
            "title": "How to Debloat macOS Safely: Services to Disable and Keep | DebloatCore",
            "description": "Which macOS background services you can turn off, which ones to leave alone, the launchctl commands, and how to undo it if something breaks.",
            "h1": "How to debloat macOS without breaking it",
            "teaser": "Which background services are optional, which to keep, and how to undo changes.",
            "lead": "Turn off only optional services, a few at a time, and write down what you changed. Leave security, power, backup, search and crash reporting alone.",
            "body": """
<h2>Services that are usually optional</h2>
<ul>
<li><strong>Usage data and advertising:</strong> services that send analytics or personalize Apple ads.</li>
<li><strong>Suggestions:</strong> Siri and Spotlight suggestions that come from the internet.</li>
<li><strong>Things you don't use:</strong> Game Center, HomeKit, News, Stocks, Sidecar.</li>
</ul>
<p>"Optional" depends on you. If you use AirDrop, Handoff or an iPad as a second display, keep the Continuity services.</p>
<h2>Services to leave on</h2>
<div class="table"><table>
<thead><tr><th scope="col">Service</th><th scope="col">Why keep it</th></tr></thead>
<tbody>
<tr><th scope="row"><code>ReportCrash</code>, <code>spindump</code></th><td>They record why an app quit or the Mac froze. Without them, a Mac that restarts by itself is much harder to diagnose.</td></tr>
<tr><th scope="row"><code>fskitd</code>, <code>fskit_agent</code></th><td>On macOS 27 they mount exFAT and FAT drives, such as USB sticks and camera cards.</td></tr>
<tr><th scope="row"><code>translationd</code></th><td>Besides translation, Quick Look previews of audio and video depend on it on macOS 27.</td></tr>
<tr><th scope="row"><code>backupd</code></th><td>Time Machine backups.</td></tr>
<tr><th scope="row"><code>mds</code>, <code>corespotlightd</code></th><td>Spotlight, and the search inside Mail and other apps.</td></tr>
<tr><th scope="row"><code>powerd</code>, <code>thermalmonitord</code></th><td>Battery, sleep and temperature.</td></tr>
</tbody></table></div>
<h2>Do it with launchctl</h2>
<p>List what is already disabled for your user, then turn one service off and on again:</p>
<pre><code>launchctl print-disabled gui/$UID
launchctl disable gui/$UID/com.apple.gamed
launchctl enable gui/$UID/com.apple.gamed</code></pre>
<p>Log out and back in for the change to take effect. macOS updates can turn services back on.</p>
<h2>Do it with DebloatCore</h2>
<ol>
<li>Open <strong>Optimize now</strong> and choose <strong>Safe</strong> or <strong>Balanced</strong>.</li>
<li>Click <strong>Preview changes</strong>. You see each service, what it does and what is blocked.</li>
<li>Apply, restart, and use your Mac for a few days before going further.</li>
</ol>
<img class="shot" src="{img}deep-debloat.webp" width="1220" height="770" alt="Deep Debloat screen listing macOS services with a description, risk level and status" loading="lazy">
<p>After a restart or a macOS update, the app shows which services came back and lets you turn them off again.</p>
<h2>If something stops working</h2>
<p>Open <strong>History and restore</strong>, pick the change and restore it. To turn everything back on without a backup, use <strong>Go back to macOS defaults</strong>. Without the app, run <code>launchctl enable</code> with the same service name and log in again.</p>
""",
            "faq": [
                ("Does debloating make a Mac faster?", "It can reduce background work and memory use, but the gain varies and is often small on recent Macs. Measure before and after with the same apps open. DebloatCore includes a 60-second baseline for that."),
                ("Do I have to disable SIP to debloat macOS?", "Not for most user services. Some system services are protected by SIP, and turning it off weakens the whole Mac. DebloatCore marks those items and never turns SIP off."),
                ("Will a macOS update undo my changes?", "It can. Updates often turn services back on, so check again after each one."),
            ],
        },
        "pt": {
            "slug": "debloat-macos", "nav": "Debloat do macOS",
            "title": "Debloat no macOS com segurança: o que desligar e o que manter | DebloatCore",
            "description": "Quais serviços em segundo plano do macOS dá para desligar, quais deixar ligados, os comandos launchctl e como desfazer se algo parar.",
            "h1": "Como fazer debloat no macOS sem quebrar nada",
            "teaser": "Quais serviços são opcionais, quais manter e como desfazer.",
            "lead": "Desligue só serviços opcionais, poucos por vez, e anote o que mudou. Deixe em paz segurança, energia, backup, busca e relatórios de falha.",
            "body": """
<h2>Serviços que costumam ser opcionais</h2>
<ul>
<li><strong>Dados de uso e publicidade:</strong> serviços que enviam estatísticas ou personalizam anúncios da Apple.</li>
<li><strong>Sugestões:</strong> sugestões da Siri e do Spotlight que vêm da internet.</li>
<li><strong>O que você não usa:</strong> Game Center, HomeKit, News, Bolsa, Sidecar.</li>
</ul>
<p>"Opcional" depende de você. Se usa AirDrop, Handoff ou o iPad como segunda tela, mantenha os serviços de Continuidade.</p>
<h2>Serviços para deixar ligados</h2>
<div class="table"><table>
<thead><tr><th scope="col">Serviço</th><th scope="col">Por que manter</th></tr></thead>
<tbody>
<tr><th scope="row"><code>ReportCrash</code>, <code>spindump</code></th><td>Registram por que um app fechou ou o Mac travou. Sem eles, fica bem mais difícil descobrir por que um Mac reinicia sozinho.</td></tr>
<tr><th scope="row"><code>fskitd</code>, <code>fskit_agent</code></th><td>No macOS 27 eles montam discos exFAT e FAT, como pen drives e cartões de câmera.</td></tr>
<tr><th scope="row"><code>translationd</code></th><td>Além da tradução, as prévias de áudio e vídeo da Visualização Rápida dependem dele no macOS 27.</td></tr>
<tr><th scope="row"><code>backupd</code></th><td>Backups do Time Machine.</td></tr>
<tr><th scope="row"><code>mds</code>, <code>corespotlightd</code></th><td>Spotlight e a busca dentro do Mail e de outros apps.</td></tr>
<tr><th scope="row"><code>powerd</code>, <code>thermalmonitord</code></th><td>Bateria, repouso e temperatura.</td></tr>
</tbody></table></div>
<h2>Pelo Terminal, com launchctl</h2>
<p>Veja o que já está desligado no seu usuário, depois desligue e ligue um serviço:</p>
<pre><code>launchctl print-disabled gui/$UID
launchctl disable gui/$UID/com.apple.gamed
launchctl enable gui/$UID/com.apple.gamed</code></pre>
<p>Saia da conta e entre de novo para valer. Atualizações do macOS podem ligar os serviços outra vez.</p>
<h2>Pelo DebloatCore</h2>
<ol>
<li>Abra <strong>Otimizar agora</strong> e escolha <strong>Seguro</strong> ou <strong>Equilibrado</strong>.</li>
<li>Clique em <strong>Ver o que muda</strong>. Aparece cada serviço, o que ele faz e o que está bloqueado.</li>
<li>Aplique, reinicie e use o Mac por alguns dias antes de ir além.</li>
</ol>
<img class="shot" src="{img}deep-debloat.webp" width="1220" height="770" alt="Tela Deep Debloat com serviços do macOS, descrição, nível de risco e situação" loading="lazy">
<p>Depois de reiniciar ou atualizar o macOS, o app mostra quais serviços voltaram e deixa desligar de novo.</p>
<h2>Se algo parar de funcionar</h2>
<p>Abra <strong>Histórico e restauração</strong>, escolha a mudança e restaure. Para religar tudo sem backup, use <strong>Voltar ao padrão do macOS</strong>. Sem o app, use <code>launchctl enable</code> com o mesmo nome de serviço e entre na conta de novo.</p>
""",
            "faq": [
                ("Debloat deixa o Mac mais rápido?", "Pode reduzir o trabalho em segundo plano e o uso de memória, mas o ganho varia e costuma ser pequeno em Macs recentes. Meça antes e depois com os mesmos apps abertos. O DebloatCore tem uma medição de 60 segundos para isso."),
                ("Preciso desligar o SIP para fazer debloat?", "Não para a maioria dos serviços do usuário. Alguns serviços do sistema são protegidos pelo SIP, e desligá-lo enfraquece o Mac inteiro. O DebloatCore marca esses itens e nunca desliga o SIP."),
                ("Uma atualização do macOS desfaz as mudanças?", "Pode desfazer. Atualizações costumam ligar serviços de novo, então confira depois de cada uma."),
            ],
        },
    },
    "space": {
        "en": {
            "slug": "free-up-disk-space-mac", "nav": "Free up space",
            "title": "How to Free Up Disk Space on a Mac for Free | DebloatCore",
            "description": "Find what fills your Mac's disk: Trash, old iPhone updates, developer caches, duplicates, snapshots and unused Apple apps. What is safe to delete and what isn't.",
            "h1": "How to free up disk space on a Mac",
            "teaser": "Where the space goes, in the order worth checking, and what not to delete.",
            "lead": "Start with the Trash and your largest files. Then look at developer caches, old iPhone updates and Apple apps you never open. Leave app data and system folders alone.",
            "body": """
<h2>Check these places first</h2>
<ol>
<li><strong>Storage settings:</strong> System Settings › General › Storage shows the totals by type.</li>
<li><strong>Trash:</strong> files keep using space until you empty it.</li>
<li><strong>Large files:</strong> videos, disk images and old downloads usually free more than any cache.</li>
<li><strong>Developer tools:</strong> Xcode builds in <code>~/Library/Developer/Xcode/DerivedData</code>, plus npm, pip, Gradle and Cargo caches. They are downloaded or built again when needed.</li>
<li><strong>iPhone and iPad updates:</strong> <code>.ipsw</code> files in <code>~/Library/iTunes</code>.</li>
<li><strong>GarageBand sounds and iMovie:</strong> they come with many Macs and can be downloaded again from the App Store.</li>
</ol>
<h2>What not to delete</h2>
<ul>
<li>Anything in <code>/System</code> or <code>/Library</code> that you don't recognize.</li>
<li><code>~/Library/Application Support</code> and <code>~/Library/Containers</code> of apps you use. They hold your data.</li>
<li>Caches of an app that is open. Quit it first.</li>
<li>Files that show a cloud icon in Finder. They take almost no space, and deleting them removes them from iCloud too.</li>
</ul>
<h2>Do it with DebloatCore</h2>
<ol>
<li>Open <strong>Storage › Cleanup</strong>. Each group shows its size and the largest items in it.</li>
<li>Uncheck what you want to keep and click <strong>Clean</strong>. The app shows the free space before and after.</li>
<li>In <strong>Files</strong>, search for large files and duplicates. Nothing is selected for you, one copy always stays, and what you choose goes to the Trash.</li>
<li>In <strong>Apps and leftovers</strong>, remove GarageBand, iMovie, Keynote, Pages or Numbers if you don't use them.</li>
</ol>
<h2>The space didn't come back?</h2>
<p>Empty the Trash. If that doesn't help, local Time Machine snapshots may be holding the deleted files. macOS removes them by itself when it needs room. You can list them with:</p>
<pre><code>tmutil listlocalsnapshots /</code></pre>
""",
            "faq": [
                ("Is it safe to delete caches on a Mac?", "Usually, if the app is closed. Apps recreate caches, so they may open more slowly once. DebloatCore skips Apple services and apps that are open."),
                ("How much free space does a Mac need?", "macOS uses free space for virtual memory and updates. As a rule of thumb, keep at least 10% of the disk free."),
                ("Do cache cleaners make a Mac faster?", "Mostly no. Cleaning helps when the disk is nearly full. Otherwise caches make apps faster, so there is no need to clean every day."),
            ],
        },
        "pt": {
            "slug": "liberar-espaco-mac", "nav": "Liberar espaço",
            "title": "Como liberar espaço no Mac de graça | DebloatCore",
            "description": "Descubra o que enche o disco do Mac: Lixeira, atualizações de iPhone, caches de desenvolvimento, duplicados e apps da Apple. O que apagar e o que não apagar.",
            "h1": "Como liberar espaço no Mac",
            "teaser": "Para onde vai o espaço, na ordem que vale conferir, e o que não apagar.",
            "lead": "Comece pela Lixeira e pelos maiores arquivos. Depois veja caches de desenvolvimento, atualizações antigas de iPhone e apps da Apple que você nunca abre. Não mexa nos dados dos apps nem nas pastas do sistema.",
            "body": """
<h2>Confira estes lugares primeiro</h2>
<ol>
<li><strong>Ajustes de armazenamento:</strong> Ajustes do Sistema › Geral › Armazenamento mostra o total por tipo.</li>
<li><strong>Lixeira:</strong> os arquivos ocupam espaço até você esvaziar.</li>
<li><strong>Arquivos grandes:</strong> vídeos, imagens de disco e downloads antigos costumam liberar mais que qualquer cache.</li>
<li><strong>Ferramentas de desenvolvimento:</strong> compilações do Xcode em <code>~/Library/Developer/Xcode/DerivedData</code> e caches do npm, pip, Gradle e Cargo. Eles são baixados ou refeitos quando precisar.</li>
<li><strong>Atualizações de iPhone e iPad:</strong> arquivos <code>.ipsw</code> em <code>~/Library/iTunes</code>.</li>
<li><strong>Sons do GarageBand e iMovie:</strong> vêm em muitos Macs e podem ser baixados de novo na App Store.</li>
</ol>
<h2>O que não apagar</h2>
<ul>
<li>Nada em <code>/System</code> ou <code>/Library</code> que você não reconheça.</li>
<li><code>~/Library/Application Support</code> e <code>~/Library/Containers</code> de apps que você usa. É onde ficam os seus dados.</li>
<li>Cache de um app aberto. Feche o app antes.</li>
<li>Arquivos com ícone de nuvem no Finder. Eles quase não ocupam espaço, e apagar também tira do iCloud.</li>
</ul>
<h2>Pelo DebloatCore</h2>
<ol>
<li>Abra <strong>Armazenamento › Limpeza</strong>. Cada grupo mostra o tamanho e os maiores itens.</li>
<li>Desmarque o que quer manter e clique em <strong>Limpar</strong>. O app mostra o espaço livre antes e depois.</li>
<li>Em <strong>Arquivos</strong>, procure os grandes e os duplicados. Nada vem marcado, uma cópia sempre fica, e o que você escolher vai para a Lixeira.</li>
<li>Em <strong>Apps e sobras</strong>, remova GarageBand, iMovie, Keynote, Pages ou Numbers se não usa.</li>
</ol>
<h2>O espaço não voltou?</h2>
<p>Esvazie a Lixeira. Se não resolver, snapshots locais do Time Machine podem estar segurando os arquivos apagados. O macOS remove sozinho quando precisa de espaço. Para ver a lista:</p>
<pre><code>tmutil listlocalsnapshots /</code></pre>
""",
            "faq": [
                ("É seguro apagar o cache do Mac?", "Em geral sim, com o app fechado. Os apps recriam o cache e podem abrir mais devagar uma vez. O DebloatCore pula os serviços da Apple e os apps abertos."),
                ("Quanto espaço livre o Mac precisa ter?", "O macOS usa o espaço livre para memória virtual e atualizações. Como regra prática, deixe pelo menos 10% do disco livre."),
                ("Limpar o cache deixa o Mac mais rápido?", "Quase nunca. A limpeza ajuda quando o disco está quase cheio. Fora isso, o cache deixa os apps mais rápidos, então não precisa limpar todo dia."),
            ],
        },
    },
    "uninstall": {
        "en": {
            "slug": "uninstall-apps-mac", "nav": "Uninstall apps",
            "title": "How to Completely Uninstall Apps on a Mac | DebloatCore",
            "description": "Remove a Mac app and the files it leaves in Library: preferences, caches, containers and login items. Manual steps and a free uninstaller.",
            "h1": "How to completely uninstall an app on a Mac",
            "teaser": "Where apps leave files behind, and how to remove them with a way back.",
            "lead": "Quit the app and move it to the Trash. Then remove its files from the Library folder in your account, because macOS leaves most of them there.",
            "body": """
<h2>Uninstall by hand</h2>
<ol>
<li>Quit the app. If the developer ships an uninstaller, use it, especially for antivirus, VPN and audio drivers.</li>
<li>Move the app from <strong>Applications</strong> to the Trash.</li>
<li>In Finder, choose Go › Go to Folder and check these places for the app's name or identifier, such as <code>com.company.app</code>:</li>
</ol>
<div class="table"><table>
<thead><tr><th scope="col">Folder</th><th scope="col">What it holds</th></tr></thead>
<tbody>
<tr><th scope="row"><code>~/Library/Application Support</code></th><td>App data, sometimes your documents</td></tr>
<tr><th scope="row"><code>~/Library/Containers</code></th><td>Data of sandboxed apps</td></tr>
<tr><th scope="row"><code>~/Library/Preferences</code></th><td>Settings</td></tr>
<tr><th scope="row"><code>~/Library/Caches</code></th><td>Temporary files</td></tr>
<tr><th scope="row"><code>~/Library/LaunchAgents</code></th><td>Items that start when you log in</td></tr>
</tbody></table></div>
<p class="warn"><strong>Look inside before deleting.</strong> Application Support and Containers can hold projects, saves or notes that exist nowhere else.</p>
<h2>Uninstall with DebloatCore</h2>
<ol>
<li>Open <strong>Uninstaller</strong> and pick the app.</li>
<li>Review the related files it found and their sizes. Files matched only by name stay unchecked.</li>
<li>Click <strong>Uninstall</strong>. Your own apps go to a quarantine you can restore from. App Store apps go to the Trash through Finder, which asks for your password.</li>
</ol>
<h2>Leftovers from apps you already deleted</h2>
<p>In <strong>Storage › Apps and leftovers</strong>, DebloatCore lists folders and settings whose app is no longer installed. An app kept outside Applications can show up there too, so check each one.</p>
""",
            "faq": [
                ("Does moving an app to the Trash uninstall it?", "It removes the app itself. Preferences, caches and data usually stay in your Library folder."),
                ("Can I uninstall Safari, Mail or other built-in apps?", "No. Apps in the system volume are protected. You can remove the optional ones: GarageBand, iMovie, Keynote, Pages and Numbers."),
                ("Can I undo an uninstall?", "In DebloatCore, yes, until you empty the quarantine or the Trash. Use History and restore, or Put Back in the Trash."),
            ],
        },
        "pt": {
            "slug": "desinstalar-apps-mac", "nav": "Desinstalar apps",
            "title": "Como desinstalar apps do Mac por completo | DebloatCore",
            "description": "Remova um app do Mac e os arquivos que ele deixa na Biblioteca: preferências, caches, dados e itens de início. Passo a passo e desinstalador grátis.",
            "h1": "Como desinstalar um app do Mac por completo",
            "teaser": "Onde os apps deixam arquivos e como remover podendo voltar atrás.",
            "lead": "Feche o app e mova para a Lixeira. Depois remova os arquivos dele na pasta Biblioteca da sua conta, porque o macOS deixa quase tudo lá.",
            "body": """
<h2>Desinstale à mão</h2>
<ol>
<li>Feche o app. Se o fabricante tiver um desinstalador, use, principalmente com antivírus, VPN e drivers de áudio.</li>
<li>Mova o app de <strong>Aplicativos</strong> para a Lixeira.</li>
<li>No Finder, use Ir › Ir para Pasta e procure o nome ou o identificador do app, como <code>com.empresa.app</code>, nestes lugares:</li>
</ol>
<div class="table"><table>
<thead><tr><th scope="col">Pasta</th><th scope="col">O que guarda</th></tr></thead>
<tbody>
<tr><th scope="row"><code>~/Library/Application Support</code></th><td>Dados do app, às vezes documentos seus</td></tr>
<tr><th scope="row"><code>~/Library/Containers</code></th><td>Dados de apps isolados pelo macOS</td></tr>
<tr><th scope="row"><code>~/Library/Preferences</code></th><td>Ajustes</td></tr>
<tr><th scope="row"><code>~/Library/Caches</code></th><td>Arquivos temporários</td></tr>
<tr><th scope="row"><code>~/Library/LaunchAgents</code></th><td>Itens que abrem quando você entra na conta</td></tr>
</tbody></table></div>
<p class="warn"><strong>Olhe dentro antes de apagar.</strong> Application Support e Containers podem ter projetos, jogos salvos ou notas que não existem em outro lugar.</p>
<h2>Desinstale com o DebloatCore</h2>
<ol>
<li>Abra <strong>Desinstalador</strong> e escolha o app.</li>
<li>Confira os arquivos relacionados e o tamanho de cada um. O que foi achado só pelo nome vem desmarcado.</li>
<li>Clique em <strong>Desinstalar</strong>. Apps da sua conta vão para uma quarentena que dá para restaurar. Apps da App Store vão para a Lixeira pelo Finder, que pede a sua senha.</li>
</ol>
<h2>Sobras de apps que você já apagou</h2>
<p>Em <strong>Armazenamento › Apps e sobras</strong>, o DebloatCore lista pastas e ajustes de apps que não estão mais no Mac. Um app guardado fora de Aplicativos também pode aparecer, então confira cada item.</p>
""",
            "faq": [
                ("Mover para a Lixeira desinstala o app?", "Remove o app em si. Preferências, caches e dados costumam ficar na pasta Biblioteca."),
                ("Dá para desinstalar o Safari, o Mail e outros apps do sistema?", "Não. Os apps no volume do sistema são protegidos. Dá para remover os opcionais: GarageBand, iMovie, Keynote, Pages e Numbers."),
                ("Dá para desfazer a desinstalação?", "No DebloatCore sim, até você esvaziar a quarentena ou a Lixeira. Use Histórico e restauração ou Pôr de Volta na Lixeira."),
            ],
        },
    },
}
