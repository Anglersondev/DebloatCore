# Validação e instalação

## Evidência de 6 de dezembro de 2026

Apple M4 Pro, 24 GB, macOS 27.3 (26C5056a), Apple Swift 6.4.2, SDK 27.2 das Command Line Tools.

| Verificação | Resultado |
| --- | --- |
| `swift package dump-package` e `bash -n` | Manifesto e dois scripts de distribuição aprovados. |
| `swift build --disable-sandbox --manifest-cache local --jobs 4` | Compilação e link de todos os produtos ARM64 concluídos. O argumento contorna a falha de inicialização do sandbox interno do SwiftPM neste ambiente de execução. |
| `swift test --disable-sandbox --manifest-cache local --jobs 4` | Interrompido em `unable to resolve module dependency: 'XCTest'`. A instalação contém Command Line Tools, sem o framework XCTest do Xcode completo. |
| Executor do núcleo compilado com `swiftc` | 58 de 58 corpos de teste passaram. A cópia isolada substituiu a importação de XCTest por Foundation e executou os mesmos corpos com asserções locais, ligados ao núcleo nativo. Cobriu compatibilidade dos identificadores, catálogos, perfis, validação e recuperação em memória. |
| CLI `debloatcore` | `info`, `memory`, `top`, `security`, `recommend`, `profiles` e `plan balanced` executados. O resultado de `profiles` e as decisões do plano foram iguais em `macveyra`. |
| `debloatcore mobileconfig ai-free` e `plutil -lint` | XML estruturalmente válido e ID legado `com.anglersondev.macveyra.profile.ai-free`. Efeito no macOS e na gestão de dispositivos aguardam teste isolado. |
| Sondas nativas em leitura | Memória, CPU, processos, bateria, volumes, snapshots locais, Spotlight, monitores, interfaces de rede, relatórios de saúde, inventário launchd e assinatura de um executável de sistema retornaram dados. O footprint do WindowServer e o estado do FileVault ficaram indisponíveis no ensaio. |
| Interface do pacote | O Dashboard abriu em inglês. Em Settings, a interface mudou para Português (Brasil) e voltou ao inglês. Em Deep Debloat, duas caixas foram marcadas e uma foi desmarcada, com contagem de 2 e depois 1. Os dois itens de Publicidade apareceram bloqueados pelo SIP na prévia, com 0 alterações elegíveis. |
| Scripts de distribuição | `scripts/build_app.sh`, `scripts/make_dmg.sh`, `codesign --verify --deep --strict`, `hdiutil verify` e `shasum -a 256 -c` passaram. O DMG foi montado em leitura e o bundle interno conferiu com o app entregue, incluindo assinatura e carregamento do catálogo. A assinatura é ad hoc. |

No ensaio, o app usou uma pasta temporária para o diário. As operações de alteração foram exercitadas em memória ou em arquivos temporários. O teste da interface parou na prévia. O botão Aplicar fica visível e só é habilitado quando o plano contém ao menos uma alteração elegível. A aplicação por serviço e a restauração real continuam restritas a validação futura em um ambiente isolado.

A rodada anterior no Linux x86_64 passou 55 XCTest em uma cópia limitada a `MacVeyraCore`, com Swift 6.4.3 e Swift Crypto no lugar de CryptoKit. O pacote integral parou em CryptoKit naquela plataforma. O manifesto do aplicativo mantém as dependências originais.

## Medição do processo

Uma sonda externa com as mesmas leituras libproc registrou o processo do app Release a cada 5 s durante 60 s no M4 Pro. Foram 13 amostras de footprint, 12 intervalos de CPU e nenhuma amostra com a janela em primeiro plano. O pico foi de 104,99 MiB e a CPU média foi de 0,023% de um núcleo lógico. A observação do app ficou aguardando amostras com a janela inativa. O pico supera a meta experimental de 30–60 MB. A comparação controlada com a janela ativa e a carga prioritária segue pendente.

## Roteiro no Mac Apple Silicon

Use Xcode 15.3 ou posterior e selecione o Xcode completo para executar XCTest.

```bash
swift build
swift test
for subcommand in info memory top security recommend profiles; do
  swift run debloatcore "$subcommand"
done
swift run debloatcore plan balanced
swift run macveyra plan balanced
swift run DebloatCoreApp
```

No Dashboard, confira as leituras e estados indisponíveis. Em **Settings**, confirme que o padrão é **English** e alterne para **Português (Brasil)**. Em **Deep Debloat**, marque dois serviços, desmarque um e revise a seleção. Compare os grupos de alterações disponíveis, já aplicadas e bloqueadas. Mantenha o teste nas prévias, com perfil gerado fora do sistema e recuperação simulada.

Para a observação de desempenho, registre versão, build, hardware, carga de trabalho, duração e se a janela ficou ativa. Use **Benchmarks** para observar footprint, CPU, memória, swap e pressão. Meça uma sessão em repouso e outra com Codex, Claude, Canva e dez abas pesadas sob uma carga reproduzível. Essa comparação ainda está pendente.

## Pacote local

```bash
scripts/build_app.sh
codesign --verify --deep --strict dist/DebloatCore.app
scripts/make_dmg.sh
hdiutil verify dist/DebloatCore-0.1.0.dmg
(cd dist && shasum -a 256 -c SHA256SUMS.txt)
open dist/DebloatCore.app
```

A assinatura ad hoc serve para validação local. O chaveiro consultado reportou zero identidades válidas para assinatura de código. A distribuição pública depende de Developer ID e notarização.
