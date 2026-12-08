# MISSION (gabarito read-only)

Copie para `.engineering/state/instances/<id>/MISSION.md` como PRIMEIRA ação de uma tarefa não trivial, antes de ler a política completa. Atualize a cada marco (e UPDATED_AT junto). Na retomada, este arquivo é lido antes de qualquer outra coisa, mas só é retomado conforme a regra de `JARVIS_BOOT.md` (STATE-FIRST): checkpoint de outra instância é EVIDÊNCIA, nunca autorização.

OWNER: <cli>@<projeto>            # identidade estável da missão (CLI/conta/projeto); NÃO prova que o executor acabou
INSTANCE: <id do EXECUTOR>        # sessão que executa agora; lease em .engineering/state/sessions/<INSTANCE>.env
STATUS: ACTIVE                    # ACTIVE | PAUSED | BLOCKED | HANDOFF | CANCELLED | DONE
UPDATED_AT: <ISO 8601 UTC>
BRANCH: <branch ou worktree>
BASE: <SHA base>
CLASSE: T0–T4
CLAIMED_BY:                       # gravado por `jarvis missions … --claim` ao assumir de outro EXECUTOR (nunca à mão)
CLAIMED_AT:
CLAIM_REASON:

PAUSED = parada de propósito (só o usuário/OWNER retoma). HANDOFF = liberada para outro executor. CANCELLED = não retomar.

## PEDIDO DO USUÁRIO (intenção, sem segredos)
> <o pedido com as palavras do usuário, MAS com cada segredo trocado por [REDACTED:<tipo>] ou pelo nome da variável (ex.: ${DATABASE_URL}); nunca copie valores de .env>

Antes de gravar, confira: nenhum token (ghp_, github_pat_, sk_live/test, xox*, AKIA…), chave privada (-----BEGIN … PRIVATE KEY-----), URL com senha ou CHAVE/TOKEN/SECRET/PASSWORD=valor real. Spec §346. Linter: `tests/check_policy.py mission-lint <arquivo>` (no repositório do Jarvis).

## PLANO
1. <passo curto>
2. <passo curto>

## FEITO
- <marco concluído + evidência curta (comando → resultado)>

## PRÓXIMO PASSO
<uma ação concreta, executável por uma sessão nova sem contexto>

## ARQUIVOS TOCADOS
- <caminho>

## DECISÕES / BLOQUEIOS
- <decisão tomada sem perguntar e por quê; bloqueio real, se houver>
