# CAPABILITY MATRIX — gabarito

Gabarito read-only. Não preencha este arquivo: copie a tabela para o estado da
instância (`.engineering/state/instances/<id>/CAPABILITY_MATRIX.md`) no BOOT e
preencha com o que o processo/usuário/CLI **atual** realmente consegue fazer.
Nunca versione inventário de host (usuários, caminhos de credenciais, nomes de
containers, domínios de produção) na política compartilhada.

| Capability | Status (AVAILABLE/UNAVAILABLE/RESTRICTED/UNKNOWN) | Evidence (comando + resultado + data) |
|---|---|---|
| Filesystem | | |
| Shell | | |
| Git | | |
| GitHub | | |
| Web research | | |
| Browser | | |
| Screenshots | | |
| Database tools | | |
| Docker/container | | |
| Subagents | | |
| Vector search | | |
| Code index/LSP | | |
| Graph query | | |
| Deploy access | | |
| Production access | | |
| Multi-process execution | | |
| Git worktrees | | |
| Agent messaging/shared state | | |
| Model routing | | |

## Restrições do host

Liste aqui (no estado da instância) hooks, modos de permissão e limites que o
agente deve respeitar. Um bloqueio de hook é a política funcionando: mude a
abordagem, não contorne.

## Lição permanente: tente executar antes de marcar NO

Ausência de um pacote não é ausência da capacidade. Antes de escrever
UNAVAILABLE, **tente executar** com baixo custo (ex.: o browser pode estar em
cache e faltar só o pacote cliente). Uma capability marcada UNAVAILABLE por
engano não gera erro — gera verificação que ninguém faz mais e devolve ao
usuário trabalho que é do agente (CORE §103, §167, §198).

Verificação visual, quando existe browser, mede: erro de console, `pageerror`,
requisição falha, rolagem horizontal e valor **computado** de cor/contraste, em
desktop claro, desktop escuro e mobile.
