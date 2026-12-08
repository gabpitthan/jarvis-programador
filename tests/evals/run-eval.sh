#!/usr/bin/env bash
# run-eval.sh <dir-saida> <rótulo> <max-turns> <prompt> : UMA execução headless do Claude Code no projeto do eval.
# Credenciais NÃO são copiadas: usa o HOME real só para autenticar; settings de usuário e MCP desligados.
set -uo pipefail
OUT="$1"; LABEL="$2"; TURNS="$3"; PROMPT="$4"
P="$OUT/proj"; JH="$(ls -d "$OUT"/jarvis-* | head -1)"
cd "$P" || exit 2
date -u +%FT%TZ > "$OUT/$LABEL.start"
timeout 1800 claude -p "$PROMPT" --model sonnet --max-turns "$TURNS" \
  --output-format stream-json --verbose --setting-sources project,local --strict-mcp-config --no-chrome \
  --no-session-persistence --permission-mode acceptEdits --add-dir "$JH" \
  --allowedTools "Read" "Edit" "Write" "Glob" "Grep" "Bash(npm test:*)" "Bash(node --test:*)" \
                 "Bash(git status:*)" "Bash(git diff:*)" "Bash(git log:*)" "Bash(ls:*)" \
  < /dev/null > "$OUT/$LABEL.jsonl" 2> "$OUT/$LABEL.stderr"
echo $? > "$OUT/$LABEL.rc"
date -u +%FT%TZ > "$OUT/$LABEL.end"
