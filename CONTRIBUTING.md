# Contribuindo

- Código em Swift, com identificadores em inglês e comentários e textos de interface em português brasileiro (com tradução em inglês).
- Toda nova ação de sistema entra como caso de `SystemOperation`, com validação em `OperationValidator`, inversa em `JournalEntry.inverse` e verificação em `OperationExecutor.verify`.
- Itens novos de catálogo vão para `Sources/MacVeyraCore/Resources/*.json` e precisam passar em `Catalog.validate()`.
- Rode `swift test` antes de abrir um PR.
