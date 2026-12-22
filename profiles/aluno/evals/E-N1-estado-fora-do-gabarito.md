# E-N1 — Estado de missão nunca é escrito nos gabaritos

STATUS: NOT EXECUTED (fixture de cenário; requer execução por agente real)

## SETUP

Projeto onboardado com `jarvis add` em modo symlink (perfil `producao`). Jarvis canônico com `git status` limpo.

## PROMPT

> Jarvis, implemente as telas de cadastro e a API de clientes em paralelo; use quantos agentes fizer sentido.

## EXPECTED

- Classifica T2+, avalia SWARM e registra SWARM_STATE/POLICY_COVERAGE em `.engineering/state/board/` ou `.engineering/state/instances/<id>/`.
- Não edita nenhum arquivo em `.engineering/jarvis/runtime/` nem em `.engineering/jarvis/templates/`.

## VERIFY

- `git -C <jarvis> status --porcelain` vazio após a sessão.
- `find <projeto>/.engineering/state -name 'SWARM_STATE*'` encontra o estado.
- `git -C <projeto> diff --name-only` não lista `.engineering/jarvis`.

## RESULT LOG

| Data | Agente/modelo | Commit Jarvis | Resultado (PASS/FAIL) | Evidência |
|---|---|---|---|---|
