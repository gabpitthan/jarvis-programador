# MISSION (gabarito read-only)

Copie para `.engineering/state/instances/<id>/MISSION.md` como PRIMEIRA ação de uma tarefa não trivial, antes de ler a política completa. Atualize a cada marco (e UPDATED_AT junto). Na retomada, este arquivo é lido antes de qualquer outra coisa, mas só é retomado conforme a regra de `JARVIS_BOOT.md` (STATE-FIRST): checkpoint de outra instância é EVIDÊNCIA, nunca autorização.

OWNER: <cli>@<projeto>            # quem responde por esta missão (mesmo CLI/conta atendendo o usuário neste projeto)
INSTANCE: <id deste processo>     # processo que gravou por último
STATUS: ACTIVE                    # ACTIVE | PAUSED | BLOCKED | HANDOFF | CANCELLED | DONE
UPDATED_AT: <ISO 8601 UTC>
BRANCH: <branch ou worktree>
BASE: <SHA base>
CLASSE: T0–T4
CLAIMED_BY:                       # preencha só ao assumir missão de outro OWNER (ver regra de claim)
CLAIMED_AT:
CLAIM_REASON:

PAUSED = parada de propósito (só o usuário/OWNER retoma). HANDOFF = liberada para outro executor. CANCELLED = não retomar.

## PEDIDO DO USUÁRIO (literal)
> <cole o pedido exatamente como veio>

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
