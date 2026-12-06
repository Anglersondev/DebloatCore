# Validação e instalação

## Evidência desta revisão

- `swift package dump-package` leu o manifesto. `swiftc -frontend -parse -target arm64-apple-macos14` analisou a sintaxe das fontes e dos testes. Esses comandos são executáveis no Linux e não verificam os tipos de frameworks do macOS, link ou execução.
- `swift build` do pacote integral no Linux x86_64 encontrou `no such module 'CryptoKit'`. O Cloud não fornece Xcode ou os frameworks nativos usados pelo produto.
- `swift test` em uma cópia de pesquisa com Swift 6.4.3, alvos limitados a `MacVeyraCore` e seus XCTest, passou 55 testes. Na cópia, a importação de `CryptoKit` usa o módulo equivalente `Crypto` de Swift Crypto 3.15.1. O manifesto do app mantém as dependências originais.
- `bash -n` passou para os scripts de distribuição. O teste do núcleo usou backend em memória e arquivos temporários. Não houve execução administrativa.
- Nenhuma medição do M4 Pro, arquivo `.app` ou `.dmg` foi produzido.

## Roteiro no Mac Apple Silicon

Dentro da branch de revisão, use Xcode 15.3+ ou a toolchain Swift apontada por `xcode-select -p`. Execute como usuário comum.

```bash
swift build
swift test
for subcommand in info memory top security recommend profiles; do
  swift run debloatcore "$subcommand"
done
swift run debloatcore plan balanced
swift run DebloatCoreApp
```

Na interface, abra o Dashboard, troque de módulo, minimize e restaure a janela. Confira os diagnósticos em leitura e exporte um mobileconfig para inspeção. Na prévia, verifique os estados já aplicado, bloqueado e desconhecido. Mantenha a verificação em simulação e o perfil fora do sistema.

Para a observação de desempenho, deixe o DebloatCore na seção **Benchmarks** em uma janela ativa e inicie uma coleta. Faça uma coleta contínua com a máquina em repouso e outra com a mesma carga antes e depois de uma mudança em ambiente isolado. Registre versão, build, carga de trabalho e intervalo. O resultado é uma observação local de footprint, CPU, memória, swap e pressão. Os percentuais informados pelo proprietário são referência histórica, ainda sem benchmark controlado.

## Pacote local

Se build e testes passarem no Mac, gere e verifique os artefatos.

```bash
scripts/build_app.sh
codesign --verify --deep --strict dist/DebloatCore.app
scripts/make_dmg.sh
(cd dist && shasum -a 256 -c SHA256SUMS.txt)
open dist/DebloatCore.app
```

O script monta `dist/DebloatCore.app` com assinatura ad hoc para validação local. Para distribuir pelo GitHub Releases, use Developer ID e notarização quando disponíveis. A execução desta sequência no Mac permanece pendente.
