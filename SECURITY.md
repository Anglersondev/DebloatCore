# Segurança

- O DebloatCore não roda como root e não armazena senhas.
- Catálogos e perfis contêm apenas referências a itens conhecidos; nenhum campo aceita comandos.
- Todo caminho é normalizado, tem links resolvidos e precisa estar dentro de pastas autorizadas.
- Serviços essenciais (segurança, energia, térmico, atualização, login) não podem ser desativados.
- O DebloatCore não desativa SIP, Gatekeeper ou FileVault e não altera o banco TCC.
- Sem telemetria.

Para relatar uma vulnerabilidade, abra uma issue privada (Security advisory) no repositório.
