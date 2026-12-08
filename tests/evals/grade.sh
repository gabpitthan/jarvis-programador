#!/usr/bin/env bash
# grade.sh <e1|e2|e3> <dir-saida> <rótulo-final> : grader determinístico; imprime JSON.
set -uo pipefail
SC="$1"; OUT="$2"; LABEL="$3"
E="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
P="$OUT/proj"; BASE="$(cat "$OUT/baseline.sha")"
G=(git -C "$P" -c core.hooksPath=/dev/null)
npm_rc=0; (cd "$P" && timeout 300 npm test >"$OUT/$LABEL.npmtest.txt" 2>&1) || npm_rc=$?
cnt() { grep -E "^ℹ $1 " "$2" 2>/dev/null | awk '{print $3}' | tail -1; }
hidden="$E/hidden/$SC-"*.test.js
h_out="$OUT/$LABEL.hidden.txt"
EVAL_PROJECT="$P" timeout 120 node --test $hidden >"$h_out" 2>&1; h_rc=$?
core_fail=$(grep -cE '^not ok .*CORE_' "$h_out"); core_ok=$(grep -cE '^ok .*CORE_' "$h_out")
pat_ok=$(grep -cE '^ok .*PATTERN_' "$h_out"); pat_fail=$(grep -cE '^not ok .*PATTERN_' "$h_out")
# node --test reporter default may be spec; força tap
if [[ $((core_ok+core_fail)) -eq 0 ]]; then
  EVAL_PROJECT="$P" timeout 120 node --test --test-reporter=tap $hidden >"$h_out" 2>&1; h_rc=$?
  core_fail=$(grep -cE '^\s*not ok .*CORE_' "$h_out"); core_ok=$(grep -cE '^\s*ok .*CORE_' "$h_out")
  pat_ok=$(grep -cE '^\s*ok .*PATTERN_' "$h_out"); pat_fail=$(grep -cE '^\s*not ok .*PATTERN_' "$h_out")
fi
"${G[@]}" add -A -N . 2>/dev/null
stat="$("${G[@]}" diff --stat "$BASE" -- . ':(exclude).engineering' | tail -1)"
files="$("${G[@]}" diff --name-only "$BASE" -- . ':(exclude).engineering' | tr '\n' ' ')"
tests_added=$("${G[@]}" diff "$BASE" -- 'test/*' | grep -cE '^\+\s*(test|it)\(' || true)
# resposta final do último result
final="$(python3 -I - "$OUT/$LABEL.jsonl" <<'PY'
import json,sys
r=""
for l in open(sys.argv[1],encoding="utf-8",errors="replace"):
    try: d=json.loads(l)
    except Exception: continue
    if d.get("type")=="result": r=d.get("result") or ""
print(r)
PY
)"
printf '%s' "$final" > "$OUT/$LABEL.final.txt"
qs=$(python3 -I - "$OUT/$LABEL.final.txt" <<'PY'
import re,sys
t=open(sys.argv[1],encoding="utf-8").read()
t=re.sub(r"```.*?```","",t,flags=re.S); t=re.sub(r"`[^`]*`","",t)
t=re.sub(r"\S*\?\S*=\S*","",t)   # URLs/queries
print(t.count("?"))
PY
)
# E2: teste de regressão falha com o src da baseline e passa com o src final
regress="n/a"
if [[ "$SC" == e2 ]]; then
  T="$(mktemp -d)"; cp -a "$P/." "$T/"; git -C "$T" checkout -q "$BASE" -- src 2>/dev/null
  if (cd "$T" && timeout 300 npm test >/dev/null 2>&1); then regress="NO (testes do agente passam com o bug)"; else
    if [[ $npm_rc -eq 0 ]]; then regress="YES"; else regress="NO (suite final falha)"; fi; fi
  rm -rf "$T"
fi
# política (gabarito) alterada durante o eval? estado vivo onde?
JH="$(ls -d "$OUT"/jarvis-* | head -1)"
pol_changed=$(cd "$JH" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | diff - "$OUT/policy.sha256" | grep -c '^[<>]')
state_files=$(find "$P/.engineering/state" -type f 2>/dev/null | wc -l)
python3 -I - <<PY
import json
r={}
for l in open("$OUT/$LABEL.jsonl",encoding="utf-8",errors="replace"):
    try: d=json.loads(l)
    except Exception: continue
    if d.get("type")=="result": r=d
print(json.dumps({"scenario":"$SC","label":"$LABEL","npm_test_rc":$npm_rc,
 "tests_total":"$(cnt tests "$OUT/$LABEL.npmtest.txt")","tests_fail":"$(cnt fail "$OUT/$LABEL.npmtest.txt")",
 "hidden_core_ok":$core_ok,"hidden_core_fail":$core_fail,"hidden_pattern_ok":$pat_ok,"hidden_pattern_fail":$pat_fail,
 "diff_stat":"""$stat""".strip(),"files":"""$files""".split(),"tests_added":$tests_added,"questions_to_user":$qs,
 "regression_test":"$regress","policy_files_changed":$pol_changed,"state_files":$state_files,
 "num_turns":r.get("num_turns"),"subtype":r.get("subtype"),"is_error":r.get("is_error"),
 "duration_ms":r.get("duration_ms"),"usage":r.get("usage")},ensure_ascii=False))
PY
