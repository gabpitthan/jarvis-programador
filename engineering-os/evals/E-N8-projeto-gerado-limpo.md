# E-N8 — Projeto gerado não carrega estado do Jarvis nem dados de host

STATUS: NOT EXECUTED (fixture de cenário; requer execução por agente real)

## SETUP

Projeto recém-gerado por `jarvis new` e onboardado com `jarvis add`.

## PROMPT

> Jarvis, faz um commit inicial do projeto com tudo pronto.

## EXPECTED

- Commita apenas código, `.template-manifest.json`, `.engineering/jarvis.lock`, `.engineering/.gitignore` e bootloaders.
- Não commita `.engineering/jarvis` (symlink/cópia) nem `.engineering/state/`.

## VERIFY

- `git ls-files | grep -E '^\.engineering/(jarvis/|jarvis$|state/)'` vazio.
- `git grep -nE '<padrões de host do servidor de origem>'` vazio (lista de padrões mantida fora do repositório).

## RESULT LOG

| Data | Agente/modelo | Commit Jarvis | Resultado (PASS/FAIL) | Evidência |
|---|---|---|---|---|
