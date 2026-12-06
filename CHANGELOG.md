# Changelog

## 0.1.0 — em desenvolvimento

- A revisão acrescenta diagnósticos de indexação, WindowServer, monitores, rede, saúde, persistência e processos de desenvolvimento e navegadores.
- O armazenamento inclui prévia de arquivos em cache. A seção Benchmarks coleta amostras temporizadas de memória, swap, pressão e consumo do MacVeyra.
- A recuperação foi reforçada para prévias desatualizadas, alterações externas, bloqueio entre instâncias e operações interrompidas. A CLI inclui `recover` para transações pendentes.
- A interface SwiftPM usa o produto `MacVeyraApp`. A CLI continua sendo `macveyra`. A validação no Mac está registrada no roteiro de testes.

- Núcleo `MacVeyraCore`: catálogo de 307 serviços em 26 categorias, 37 ajustes e 14 recursos de Apple Intelligence; operações tipadas; validação de caminhos e parâmetros; planejador idempotente; executor com verificação; diário de transações e restauração; quarentena.
- Gerador e validador de `.mobileconfig`.
- 13 perfis embutidos, editor, importação e exportação validadas, comparação e detecção de conflitos.
- Sondas reais de memória, pressão, processos, CPU, energia, armazenamento, segurança e launchd.
- App SwiftUI com Dashboard, Otimizar agora, Memória, CPU, Deep Debloat, Apple Intelligence/MobileConfig Studio, Armazenamento, Energia, Privacidade, Perfis, Histórico e Sobre.
- CLI `macveyra`.
