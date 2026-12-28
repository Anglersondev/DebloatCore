# Avisos de terceiros

O DebloatCore reaproveita ideias e, em alguns pontos, trechos adaptados de projetos com licença MIT.
Projetos com GPL, AGPL, Commons Clause ou sem licença foram usados só como referência de ideias e
reimplementados do zero (ver `docs/UPSTREAM_COVERAGE.md`).

| Projeto | Licença | Onde foi usado |
|---|---|---|
| [Leftovers](https://github.com/arpwal/leftovers) — © 2026 Arpit Agarwal | MIT | `Sources/MacVeyraCore/Diagnostics/LeakDetector.swift` (sessões de agentes, servidores MCP repetidos, heurísticas e limites de vazamento, lista de processos protegidos) |
| [mac-os-debloat](https://github.com/OleksandrKrupko/mac-os-debloat) — © 2026 Oleksandr Krupko | MIT | ideia de reaplicar desativações ao iniciar (`ProfileGuard`, `LoginAgent`) e parte do catálogo de serviços |
| [RemoveMacAI](https://github.com/omlahore/RemoveMacAI) — © 2026 omlahore | MIT | catálogo de recursos de IA, remoção experimental de modelos e URL de bloqueio de downloads revisada na v1.3.4 |
| [pared](https://github.com/4evy/pared) — © 2026 4evy | MIT | mapeamento original do Unified Asset Framework, conjuntos de modelos e bloqueio de downloads (via RemoveMacAI) |
| [PureMac](https://github.com/momenbasel/PureMac) — © 2026 PureMac Contributors | MIT | categorias de limpeza e comparação de pastas |
| [machete](https://github.com/rayone/machete) — © 2026 Machete Contributors | MIT | ideias de ajustes |

## Texto da licença MIT

```
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
