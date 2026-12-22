#!/usr/bin/env bash
# Regenera profiles/aluno a partir de engineering-os/ (mesmo Core/Spec/módulos).
# Só estes arquivos são do perfil (editados à mão, preservados): OVERLAY.
# Só um arquivo da política é derivado e retocado: runtime/MODULE_ROUTER.md (liga modules/aluno.md).
#   profiles/build-aluno.sh           regenera
#   profiles/build-aluno.sh --check   sai 1 se profiles/aluno divergir do que seria gerado
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
OS="$HERE/../engineering-os"; OUT="$HERE/aluno"
OVERLAY=(modules/aluno.md BOOTLOADER.md GUIA_DO_ALUNO.md)
ROUTER_LINE='- `modules/aluno.md` (perfil aluno: regras que sobrepõem o resto, exceto segurança/dados/backup)'

build() {  # $1 = destino
  local d="$1" f
  mkdir -p "$d"
  (cd "$OS" && tar --exclude='*.local.md' -cf - .) | tar -xf - -C "$d"
  for f in "${OVERLAY[@]}"; do mkdir -p "$d/$(dirname "$f")"; cp -- "$OUT/$f" "$d/$f"; done
  # liga o módulo no roteador: logo depois de "Always load:" -> JARVIS_BOOT.md
  awk -v L="$ROUTER_LINE" '{print} /^- `JARVIS_BOOT.md`/ && !done {print L; done=1}' "$OS/runtime/MODULE_ROUTER.md" > "$d/runtime/MODULE_ROUTER.md"
  grep -qF -- "$ROUTER_LINE" "$d/runtime/MODULE_ROUTER.md" || { echo "erro: MODULE_ROUTER.md sem a linha JARVIS_BOOT.md" >&2; exit 1; }
}
for f in "${OVERLAY[@]}"; do [[ -f "$OUT/$f" ]] || { echo "erro: arquivo do perfil ausente: profiles/aluno/$f" >&2; exit 1; }; done
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
build "$tmp/aluno"
if [[ "${1:-}" == --check ]]; then
  diff -r "$tmp/aluno" "$OUT" >/dev/null || { echo "profiles/aluno diverge de engineering-os (rode profiles/build-aluno.sh)" >&2; diff -rq "$tmp/aluno" "$OUT" >&2 || true; exit 1; }
  echo "profiles/aluno em dia"; exit 0
fi
rm -rf "$OUT"; mv "$tmp/aluno" "$OUT"
echo "profiles/aluno regenerado de engineering-os"
