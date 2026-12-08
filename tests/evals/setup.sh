#!/usr/bin/env bash
# setup.sh <base|cand> <dir-saida> : Jarvis do braço (export do SHA) + projeto limpo do mini-app com jarvis add.
#   base = d0fc9c4 (sem `jarvis new`: export do template por git archive + git init, equivalente manual)
#   cand = b853aba (`jarvis new` + `jarvis add`)
#   new  = SHA em $NEW_SHA (N10F: state-first + boot enxuto), mesmo fluxo do cand
set -euo pipefail
ARM="$1"; OUT="$2"
WT="$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)"
case "$ARM" in base) SHA=d0fc9c4249721f2e4a9c06df7b3bb8be9d1e56f7;; cand) SHA=b853aba9aadb81fc73e4531a51b29852963f6fe2;; new) SHA="${NEW_SHA:?defina NEW_SHA}";; *) exit 2;; esac
G=(git -c user.name=eval -c user.email=eval@localhost -c commit.gpgsign=false -c core.hooksPath=/dev/null -c init.defaultBranch=main)
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd -P)"
JH="$OUT/jarvis-$ARM"; rm -rf "$JH"; mkdir -p "$JH"
git -C "$WT" archive "$SHA" | tar -x -C "$JH"
TPL="$OUT/template"; rm -rf "$TPL"; cp -a "$WT/tests/evals/fixtures/mini-app" "$TPL"
"${G[@]}" init -q "$TPL"; "${G[@]}" -C "$TPL" add -A; "${G[@]}" -C "$TPL" commit -qm "mini-app"
P="$OUT/proj"; rm -rf "$P"
export JARVIS_WORKSPACE="$OUT/ws"
if [[ "$ARM" == cand || "$ARM" == new ]]; then
  bash "$JH/workspace/jarvis" new "$P" --template "$TPL" >/dev/null
else
  mkdir -p "$P"; git -C "$TPL" archive HEAD | tar -x -C "$P"; rm -f "$P/template.manifest"
  "${G[@]}" init -q "$P"; "${G[@]}" -C "$P" add -A; "${G[@]}" -C "$P" commit -qm "projeto a partir do mini-app"
fi
bash "$JH/workspace/jarvis" add "$P" >/dev/null
"${G[@]}" -C "$P" add -A; "${G[@]}" -C "$P" commit -qm "jarvis add" || true
# snapshot da política para detectar escrita no gabarito durante o eval
(cd "$JH" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) > "$OUT/policy.sha256"
"${G[@]}" -C "$P" rev-parse HEAD > "$OUT/baseline.sha"
echo "$OUT"
