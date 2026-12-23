#!/usr/bin/env bash
# Testes do ENGINEERING OS / JARVIS: script `workspace/jarvis`, `install.sh`,
# gerador `jarvis new` e verificações estáticas de política.
#
#   tests/run.sh                 roda tudo
#   tests/run.sh J04 G01         roda só os testes cujo id começa com esses prefixos
#   JARVIS_UNDER_TEST=<dir> tests/run.sh   testa outra árvore do Jarvis (ex.: export do SHA base)
#
# Shell puro, sem dependências além de coreutils/git/python3. Cada teste é uma
# função `t_<ID>_<nome>` que retorna 0 (PASS), 1 (FAIL) ou 77 (SKIP/NOT EXECUTED),
# para migrar 1:1 para bats-core (`@test`) se ele for instalado.
#
# Isolamento: cada teste roda num diretório próprio de `mktemp -d`, com uma
# CÓPIA do Jarvis, `env -i`, HOME/JARVIS_WORKSPACE temporários e um PATH que só
# contém as ferramentas listadas em TOOLS + stubs (claude/codex/tmux). Nada toca
# o registro real (~/.jarvis-workspace), o tmux do host ou o checkout original.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${JARVIS_UNDER_TEST:-$ROOT}"
TOOLS=(bash sh env cat mkdir touch awk sed grep readlink dirname basename cp mv rm ln
       date pwd column printf tr head tail ls mktemp chmod sort git sha256sum find wc
       cut stat realpath rmdir flock tar xargs comm diff cmp od uname id tee sleep python3)
HOST_STRINGS='usekonnex|claudeuser|git-credentials-konnex|whitelabel|whaticket|konnex|/root/'

PASS=0; FAIL=0; SKIP=0; FAILED=(); SKIPPED=()
T=""            # sandbox do teste atual
RC=0            # exit code do último run_*

# ---------------------------------------------------------------- harness
real_tool() { local p; p="$(type -P "$1" 2>/dev/null)" || return 1; printf '%s\n' "$p"; }

SBLIST=""      # sandboxes criados (inclusive por testes que recriam o sandbox dentro do subshell)
new_sandbox() {
  T="$(mktemp -d "${TMPDIR:-/tmp}/jarvis-test.XXXXXX")"
  [[ -n "$SBLIST" ]] && printf '%s\n' "$T" >> "$SBLIST"
  mkdir -p "$T/home" "$T/bin" "$T/j"
  local t p
  for t in "${TOOLS[@]}"; do p="$(real_tool "$t")" && ln -s "$p" "$T/bin/$t"; done
  # cópia do Jarvis sob teste, sem .git nem tests (estado da árvore de trabalho)
  (cd "$SRC" && tar --exclude=./.git --exclude=./tests --exclude=./profiles/producao -cf - .) | tar -xf - -C "$T/j"
  # stub de tmux: registra a chamada; has-session falha; list-windows vazio
  cat > "$T/bin/tmux" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$TMUX_LOG"
case "$1" in has-session) exit 1;; esac
exit 0
EOF
  chmod +x "$T/bin/tmux"
}
stub_cli() { local c; for c in "$@"; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$c"; chmod +x "$T/bin/$c"; done; }
cleanup_sandbox() { [[ -n "$T" && -d "$T" ]] && { chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"; }; T=""; }

# roda o jarvis da cópia, ambiente limpo
run_j() { run_with "$T/j/workspace/jarvis" "$@"; }
run_with() {
  local script="$1"; shift
  env -i HOME="$T/home" JARVIS_WORKSPACE="${WS:-$T/ws}" PATH="$T/bin" LANG=C.UTF-8 \
      TMUX_LOG="$T/tmux.log" bash "$script" "$@" >"$T/out" 2>"$T/err"
  RC=$?
}
# git dentro do sandbox, sem config do usuário nem hooks
tgit() { env -i HOME="$T/home" PATH="$T/bin" GIT_CONFIG_NOSYSTEM=1 git -c user.name=t -c user.email=t@t \
             -c core.hooksPath=/dev/null -c commit.gpgsign=false -c init.defaultBranch=main "$@"; }

fail_msg() { echo "    $*" >> "$T/.fail"; return 1; }
assert_rc()    { [[ "$RC" -eq "$1" ]] || fail_msg "exit=$RC esperado=$1; stderr: $(head -c 300 "$T/err")"; }
assert_rc_ne0(){ [[ "$RC" -ne 0 ]] || fail_msg "esperava exit≠0, veio 0; stdout: $(head -c 200 "$T/out")"; }
# recusa do gerador: exit≠0 E mensagem do próprio gerador (evita PASS vacuo por "subcomando desconhecido")
assert_new_refused(){ assert_rc_ne0 && { grep -qF "erro (new):" "$T/err" || fail_msg "recusa não veio do gerador: $(head -c 200 "$T/err")"; }; }
assert_file()  { [[ -f "$1" ]] || fail_msg "arquivo ausente: ${1#"$T"/}"; }
assert_nofile(){ [[ ! -e "$1" && ! -L "$1" ]] || fail_msg "não devia existir: ${1#"$T"/}"; }
assert_grep()  { grep -qF -- "$2" "$1" 2>/dev/null || fail_msg "'$2' ausente em ${1#"$T"/}"; }
assert_nogrep(){ ! grep -qF -- "$2" "$1" 2>/dev/null || fail_msg "'$2' não devia estar em ${1#"$T"/}"; }
count_fixed()  { grep -cF -- "$2" "$1" 2>/dev/null || true; }
# linha exata no registro (compara strings, sem regex)
reg_has() { awk -v L="$1" 'BEGIN{L=ENVIRON["L"]} $0==L{f=1} END{exit !f}' L="$1" "${WS:-$T/ws}/projects" 2>/dev/null; }
reg_lines_for() { awk -F'|' -v n="$1" '$1==n' "${WS:-$T/ws}/projects" 2>/dev/null | wc -l; }
assert_reg()   { L="$1" awk 'BEGIN{L=ENVIRON["L"]} $0==L{f=1} END{exit !f}' "${WS:-$T/ws}/projects" 2>/dev/null \
                   || fail_msg "registro sem a linha: $1 :: $(cat "${WS:-$T/ws}/projects" 2>/dev/null | tr '\n' ';')"; }

# ---------------------------------------------------------------- J: workspace/jarvis
t_J01_add_sem_cli_detectado() {
  mkdir -p "$T/p"; run_j add "$T/p"
  assert_rc 0 && assert_file "$T/p/CLAUDE.md" && assert_grep "$T/p/CLAUDE.md" "<!-- JARVIS:BEGIN" \
    && assert_reg "p|$T/p|producao"
}
t_J02_add_com_claude_e_codex() {
  stub_cli claude codex; mkdir -p "$T/p"; run_j add "$T/p"
  assert_rc 0 || return 1
  local f; for f in CLAUDE.md AGENTS.md; do assert_grep "$T/p/$f" "<!-- JARVIS:BEGIN v=2 profile=producao" || return 1; assert_grep "$T/p/$f" "<!-- JARVIS:END -->" || return 1; done
  local gi="$T/p/.engineering/.gitignore"
  assert_grep "$gi" "state/" && assert_grep "$gi" "/jarvis" && assert_grep "$gi" "/jarvis.anterior-*" \
    && assert_grep "$T/p/.engineering/jarvis.lock" "profile=producao"
}
t_J03_add_idempotente() {
  stub_cli claude codex; mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  assert_file "$T/p/.engineering/jarvis.lock" || return 1
  local f sums1 sums2
  sums1="$(cd "$T/p" && sha256sum CLAUDE.md AGENTS.md .engineering/.gitignore .engineering/jarvis.lock 2>&1)"
  run_j add "$T/p"; assert_rc 0 || return 1
  sums2="$(cd "$T/p" && sha256sum CLAUDE.md AGENTS.md .engineering/.gitignore .engineering/jarvis.lock 2>&1)"
  [[ "$sums1" == "$sums2" ]] || fail_msg "arquivos mudaram no 2º add"$'\n'"$sums1"$'\n'"$sums2" || return 1
  [[ "$(reg_lines_for p)" -eq 1 ]] || fail_msg "registro com $(reg_lines_for p) linhas para p"
}
t_J04_troca_de_perfil_atualiza_bootloader() {
  stub_cli claude; mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  run_j profile new lite; assert_rc 0 || return 1
  run_j add "$T/p" --profile lite; assert_rc 0 || return 1
  assert_grep "$T/p/CLAUDE.md" "profile=lite" && assert_nogrep "$T/p/CLAUDE.md" "producao" \
    && [[ "$(count_fixed "$T/p/CLAUDE.md" "<!-- JARVIS:BEGIN")" -eq 1 ]] || fail_msg "bloco não atualizado/duplicado" || return 1
  assert_grep "$T/p/.engineering/jarvis.lock" "profile=lite" && assert_reg "p|$T/p|lite"
}
t_J05_preserva_texto_do_usuario_e_marcador_por_substring() {
  stub_cli claude; mkdir -p "$T/p"
  { printf '# Minhas regras\nUse tabs.\n\n'; cat "$T/j/engineering-os/adapters/GENERIC_AGENT_BOOT.md"; } > "$T/p/CLAUDE.md"
  run_j add "$T/p"; assert_rc 0 || return 1
  run_j add "$T/p"; assert_rc 0 || return 1
  assert_grep "$T/p/CLAUDE.md" "Use tabs." && \
    [[ "$(count_fixed "$T/p/CLAUDE.md" "<!-- JARVIS:BEGIN")" -eq 1 ]] || fail_msg "esperava 1 bloco gerenciado, veio $(count_fixed "$T/p/CLAUDE.md" "<!-- JARVIS:BEGIN")"
}
t_J06_nome_com_ponto_nao_sobrescreve() {
  mkdir -p "$T/x/aXb" "$T/y/a.b"
  run_j add "$T/x/aXb"; assert_rc 0 || return 1
  run_j add "$T/y/a.b"; assert_rc 0 || return 1
  run_j add "$T/y/a.b"; assert_rc 0 || return 1
  assert_reg "aXb|$T/x/aXb|producao" && assert_reg "a.b|$T/y/a.b|producao"
}
t_J07_caminhos_com_caracteres_especiais() {
  local d n
  for d in "$T/q&r/p1" "$T/h#h/p2" "$T/sp ace/p3" "$T/b\\s/p4"; do
    mkdir -p "$d"; n="$(basename "$d")"
    run_j add "$d"; assert_rc 0 || return 1
    run_j add "$d"; assert_rc 0 || return 1
    assert_reg "$n|$d|producao" || return 1
    [[ "$(reg_lines_for "$n")" -eq 1 ]] || fail_msg "$(reg_lines_for "$n") linhas para $n" || return 1
  done
}
t_J08_caminho_com_pipe_ou_newline_rejeitado() {
  local d
  for d in "$T/a|b" "$T/n"$'\n'"l"; do
    mkdir -p "$d"; run_j add "$d"
    assert_rc_ne0 || return 1
    assert_nofile "$d/.engineering" || return 1
  done
}
t_J09_colisao_de_basename() {
  mkdir -p "$T/c1/app" "$T/c2/app"
  run_j add "$T/c1/app"; assert_rc 0 || return 1
  run_j add "$T/c2/app"; assert_rc_ne0 || return 1
  assert_reg "app|$T/c1/app|producao" || return 1
  assert_nofile "$T/c2/app/.engineering" || return 1
  run_j add "$T/c2/app" --name app2; assert_rc 0 || return 1
  assert_reg "app2|$T/c2/app|producao" && assert_reg "app|$T/c1/app|producao"
}
t_J10_perfil_com_traversal_rejeitado() {
  mkdir -p "$T/p" "$T/esc"
  run_j add "$T/p" --profile ../../esc; assert_rc_ne0 || return 1
  run_j add "$T/p" --profile "$T/esc"; assert_rc_ne0 || return 1
  assert_nofile "$T/p/.engineering" || return 1
  run_j profile new ../../escaped; assert_rc_ne0 || return 1
  assert_nofile "$T/escaped" || return 1
  run_j profile new a/b; assert_rc_ne0 || return 1
  assert_nofile "$T/j/profiles/a"
}
t_J11_recusa_instalar_dentro_do_jarvis() {
  local before after
  before="$(cd "$T/j" && find . -path ./profiles -prune -o -print | sort)"
  run_j add "$T/j"; assert_rc_ne0 || return 1
  run_j add "$T/j/engineering-os"; assert_rc_ne0 || return 1
  run_j add "$T/j/workspace"; assert_rc_ne0 || return 1
  after="$(cd "$T/j" && find . -path ./profiles -prune -o -print | sort)"
  [[ "$before" == "$after" ]] || fail_msg "árvore do Jarvis mudou: $(diff <(echo "$before") <(echo "$after") | head -5)"
}
t_J12_help_sem_efeito_colateral() {
  WS="$T/ws-novo" run_j --help
  assert_rc 0 && assert_grep "$T/out" "jarvis add" && assert_nofile "$T/ws-novo"
}
t_J13_sem_permissao_nao_deixa_estado_parcial() {
  mkdir -p "$T/ro" "$T/p"
  chmod 555 "$T/ro"; run_j add "$T/ro"; chmod 755 "$T/ro"
  assert_rc_ne0 || return 1; assert_nofile "$T/ro/.engineering" || return 1
  printf 'meu\n' > "$T/p/CLAUDE.md"; chmod 444 "$T/p/CLAUDE.md"
  run_j add "$T/p"; chmod 644 "$T/p/CLAUDE.md"
  assert_rc_ne0 || return 1; assert_nofile "$T/p/.engineering" || return 1
  [[ ! -s "$T/ws/projects" ]] || fail_msg "registrou apesar do erro: $(cat "$T/ws/projects")"
}
t_J14_copy_sem_dados_de_host() {
  mkdir -p "$T/p"; run_j add "$T/p" --copy; assert_rc 0 || return 1
  [[ -d "$T/p/.engineering/jarvis" && ! -L "$T/p/.engineering/jarvis" ]] || fail_msg "--copy não criou diretório" || return 1
  assert_file "$T/p/.engineering/jarvis/JARVIS_CORE.md" || return 1
  local hits; hits="$(grep -rlE "$HOST_STRINGS" "$T/p/.engineering/jarvis" 2>/dev/null)"
  [[ -z "$hits" ]] || fail_msg "dados de host copiados: $hits" || return 1
  assert_grep "$T/p/.engineering/jarvis.lock" "mode=copy"
}
t_J15_git_status_do_projeto_so_mostra_versionaveis() {
  stub_cli claude; mkdir -p "$T/p"; tgit -C "$T/p" init -q
  run_j add "$T/p"; assert_rc 0 || return 1
  run_j add "$T/p" --copy; assert_rc 0 || return 1   # gera jarvis.anterior-* também? não deve aparecer
  local got; got="$(tgit -C "$T/p" status --porcelain --untracked-files=all | sed 's/^?? //' | LC_ALL=C sort | tr '\n' ' ')"
  [[ "$got" == ".engineering/.gitignore .engineering/jarvis.lock CLAUDE.md " ]] || fail_msg "git status: $got"
}
t_J16_argumentos_invalidos() {
  mkdir -p "$T/p"
  run_j add; assert_rc_ne0 || return 1
  run_j add --bogus "$T/p"; assert_rc_ne0 || return 1
  run_j add "$T/p" "$T/p"; assert_rc_ne0 || return 1
  run_j bogus; assert_rc_ne0 || return 1
  run_j add "$T/nao-existe"; assert_rc_ne0 || return 1
  run_j add "$T/p" --name 'x|y'; assert_rc_ne0 || return 1
  assert_nofile "$T/p/.engineering"
}
t_J17_install_sh_delega() {
  stub_cli claude; mkdir -p "$T/p"; run_with "$T/j/install.sh" "$T/p"
  assert_rc 0 && assert_grep "$T/p/CLAUDE.md" "<!-- JARVIS:BEGIN" && assert_file "$T/p/.engineering/jarvis.lock"
}
t_J18_up_sanitiza_nome_da_sessao_tmux() {
  stub_cli claude; mkdir -p "$T/a.b"; run_j up "$T/a.b" claude
  assert_rc 0 || return 1
  assert_grep "$T/tmux.log" "new-session -d -s a_b" || return 1
  if grep -qE -- '(-s|-t) a\.b' "$T/tmux.log"; then fail_msg "tmux recebeu nome não sanitizado: $(tr '\n' ';' < "$T/tmux.log")"; fi
}
t_J19_invocado_por_symlink() {
  stub_cli claude; mkdir -p "$T/bin2" "$T/p"; ln -s "$T/j/workspace/jarvis" "$T/bin2/jarvis"
  run_with "$T/bin2/jarvis" add "$T/p"; assert_rc 0 || return 1
  [[ "$(readlink -f "$T/p/.engineering/jarvis")" == "$(readlink -f "$T/j/engineering-os")" ]] \
    || fail_msg "política aponta para $(readlink -f "$T/p/.engineering/jarvis")"
}
t_J20_sintaxe_e_shellcheck() {
  local f; for f in workspace/jarvis install.sh; do bash -n "$T/j/$f" || fail_msg "bash -n $f" || return 1; done
  bash -n "$ROOT/tests/run.sh" || fail_msg "bash -n tests/run.sh" || return 1
  if type -P shellcheck >/dev/null; then shellcheck -S warning "$T/j/workspace/jarvis" "$T/j/install.sh" >"$T/err" 2>&1 || fail_msg "shellcheck: $(head -c 400 "$T/err")"
  else echo "    shellcheck não instalado: parte estática NOT EXECUTED" >> "$T/.note"; fi
}

# ---------------------------------------------------------------- G: jarvis new
# template-fixture: repositório git com allow-list
make_template() {  # $1=dir
  local d="$1"; mkdir -p "$d/src" "$d/docs"
  tgit init -q "$d"
  printf '# Base\n' > "$d/README.md"
  printf 'console.log("ok")\n' > "$d/src/app.js"
  printf '#!/bin/sh\necho run\n' > "$d/src/run.sh"; chmod +x "$d/src/run.sh"
  printf 'DATABASE_URL=postgres://app:CHANGE_ME@127.0.0.1:5432/app\nSESSION_SECRET=\n' > "$d/.env.example"
  printf 'interno\n' > "$d/docs/notas.md"
  printf '# allow-list do template\nREADME.md\nsrc/\n.env.example\n' > "$d/template.manifest"
  tgit -C "$d" add -A && tgit -C "$d" commit -q -m init
}
tpl_sha() { tgit -C "$1" rev-parse HEAD; }

t_G01_gera_a_partir_do_sha_com_manifest() {
  make_template "$T/tpl"; local sha; sha="$(tpl_sha "$T/tpl")"
  run_j new "$T/out1" --template "$T/tpl" --ref "$sha" --no-add; assert_rc 0 || return 1
  local m="$T/out1/.template-manifest.json"; assert_file "$m" || return 1
  assert_grep "$m" "\"template_sha\": \"$sha\"" || return 1
  local got; got="$(cd "$T/out1" && find . -path ./.git -prune -o -type f -print | sed 's#^\./##' | LC_ALL=C sort | tr '\n' ' ')"
  [[ "$got" == ".env.example .template-manifest.json README.md src/app.js src/run.sh " ]] || fail_msg "arquivos: $got" || return 1
  local f h; for f in README.md src/app.js src/run.sh .env.example; do
    h="$(sha256sum "$T/out1/$f" | cut -d' ' -f1)"; assert_grep "$m" "\"path\": \"$f\", \"sha256\": \"$h\"" || return 1; done
  [[ -x "$T/out1/src/run.sh" ]] || fail_msg "modo executável perdido"
}
t_G02_nao_exporta_arquivos_nao_versionados() {
  make_template "$T/tpl"; local sha; sha="$(tpl_sha "$T/tpl")"
  printf 'SEGREDO=1\n' > "$T/tpl/.env"; printf 'x\n' > "$T/tpl/src/secret.txt"; printf 'mudado\n' >> "$T/tpl/README.md"
  run_j new "$T/out1" --template "$T/tpl" --ref "$sha"; assert_rc 0 || return 1
  assert_nofile "$T/out1/.env" && assert_nofile "$T/out1/src/secret.txt" && assert_nogrep "$T/out1/README.md" "mudado"
}
t_G03_arvore_suja_sem_ref_aborta() {
  make_template "$T/tpl"; printf 'x\n' > "$T/tpl/src/novo.js"
  run_j new "$T/out1" --template "$T/tpl"; assert_new_refused || return 1
  assert_nofile "$T/out1" && assert_grep "$T/err" "src/novo.js"
}
t_G04_segredo_versionado_aborta() {
  local f
  for f in .env config/.env.production keys/server.pem db/dump.sql.gz; do
    cleanup_sandbox; new_sandbox
    make_template "$T/tpl"; mkdir -p "$T/tpl/$(dirname "$f")"; printf 'x\n' > "$T/tpl/$f"
    tgit -C "$T/tpl" add -f -A && tgit -C "$T/tpl" commit -q -m segredo
    run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
    assert_new_refused || { fail_msg "caso $f"; return 1; }
    assert_nofile "$T/out1" || return 1
  done
}
t_G05_conteudo_com_chave_privada_aborta() {
  make_template "$T/tpl"
  printf -- '-----BEGIN RSA PRIVATE KEY-----\nMIIE\n-----END RSA PRIVATE KEY-----\n' > "$T/tpl/src/cfg.js"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m k
  run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
  assert_new_refused && assert_nofile "$T/out1" && assert_nogrep "$T/err" "MIIE"
}
t_G06_estado_jarvis_versionado_aborta() {
  local f
  for f in .engineering/state/instances/x/SWARM_STATE.md .engineering/jarvis/JARVIS_CORE.md; do
    cleanup_sandbox; new_sandbox
    make_template "$T/tpl"; mkdir -p "$T/tpl/$(dirname "$f")"; printf 'x\n' > "$T/tpl/$f"
    tgit -C "$T/tpl" add -f -A && tgit -C "$T/tpl" commit -q -m estado
    run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
    assert_new_refused || { fail_msg "caso $f"; return 1; }
    assert_nofile "$T/out1" || return 1
  done
}
t_G07_destino_invalido() {
  make_template "$T/tpl"; local sha; sha="$(tpl_sha "$T/tpl")"
  mkdir -p "$T/cheio"; printf 'x\n' > "$T/cheio/a"
  run_j new "$T/cheio" --template "$T/tpl" --ref "$sha"; assert_new_refused || return 1
  [[ "$(ls -A "$T/cheio")" == "a" ]] || fail_msg "destino não-vazio alterado" || return 1
  run_j new "$T/tpl/sub" --template "$T/tpl" --ref "$sha"; assert_new_refused || return 1; assert_nofile "$T/tpl/sub" || return 1
  run_j new "$T/j/novo" --template "$T/tpl" --ref "$sha"; assert_new_refused || return 1; assert_nofile "$T/j/novo" || return 1
  mkdir -p "$T/vazio"; run_j new "$T/vazio" --template "$T/tpl" --ref "$sha"; assert_rc 0
}
t_G08_falha_no_meio_nao_deixa_parcial() {
  make_template "$T/tpl"; local sha; sha="$(tpl_sha "$T/tpl")"
  rm "$T/bin/sha256sum"; printf '#!/bin/sh\nexit 1\n' > "$T/bin/sha256sum"; chmod +x "$T/bin/sha256sum"
  run_j new "$T/out1" --template "$T/tpl" --ref "$sha"; assert_new_refused || return 1
  assert_nofile "$T/out1" || return 1
  local left; left="$(find "$T" -maxdepth 1 -name '.jarvis-new.*')"
  [[ -z "$left" ]] || fail_msg "staging não limpo: $left"
}
t_G09_deterministico() {
  make_template "$T/tpl"; local sha; sha="$(tpl_sha "$T/tpl")"
  run_j new "$T/o1" --template "$T/tpl" --ref "$sha"; assert_rc 0 || return 1
  run_j new "$T/o2" --template "$T/tpl" --ref "$sha"; assert_rc 0 || return 1
  diff <(grep -v '"generated_at"' "$T/o1/.template-manifest.json") <(grep -v '"generated_at"' "$T/o2/.template-manifest.json") >/dev/null \
    || fail_msg "manifests diferem: $(diff "$T/o1/.template-manifest.json" "$T/o2/.template-manifest.json" | head -6)"
}
t_G10_ref_invalida() {
  make_template "$T/tpl"
  run_j new "$T/o1" --template "$T/tpl" --ref deadbeefdeadbeef; assert_new_refused || return 1
  local tree; tree="$(tgit -C "$T/tpl" rev-parse 'HEAD^{tree}')"
  run_j new "$T/o1" --template "$T/tpl" --ref "$tree"; assert_new_refused || return 1
  run_j new "$T/o1" --template "$T/nao-existe" --ref HEAD; assert_new_refused || return 1
  assert_nofile "$T/o1"
}
t_G11_novo_historico_com_um_commit() {
  make_template "$T/tpl"; printf 'v2\n' >> "$T/tpl/README.md"; tgit -C "$T/tpl" commit -qam v2
  local sha; sha="$(tpl_sha "$T/tpl")"
  run_j new "$T/o1" --template "$T/tpl" --ref "$sha"; assert_rc 0 || return 1
  [[ "$(tgit -C "$T/o1" log --oneline | wc -l)" -eq 1 ]] || fail_msg "histórico: $(tgit -C "$T/o1" log --oneline)" || return 1
  tgit -C "$T/o1" log -1 --format=%B | grep -qF "Template-SHA: $sha" || fail_msg "commit sem Template-SHA" || return 1
  [[ -z "$(tgit -C "$T/o1" status --porcelain)" ]] || fail_msg "árvore gerada suja"
}
t_G12_sem_template_manifest_aborta() {
  make_template "$T/tpl"; tgit -C "$T/tpl" rm -q template.manifest && tgit -C "$T/tpl" commit -q -m sem
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
  assert_new_refused && assert_nofile "$T/o1" && assert_grep "$T/err" "template.manifest"
}
t_G13_symlink_para_fora_aborta() {
  make_template "$T/tpl"; ln -s ../../../etc/passwd "$T/tpl/src/link"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m link
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
  assert_new_refused && assert_nofile "$T/o1"
}

# ---------------------------------------------------------------- A: perfil aluno, new --profile aluno, up --duplo
OWNER_RE='77\.216\.220\.186|usekonnex|shoviraal|gabpitthan|/home/gabriel'
tree_hash() { (cd "$1" && find . -type f -o -type l | LC_ALL=C sort | while IFS= read -r f; do
    if [[ -L "$f" ]]; then printf 'L %s %s\n' "$f" "$(readlink "$f")"; else printf 'F %s %s\n' "$f" "$(sha256sum < "$f" | cut -c1-64)"; fi; done | sha256sum | cut -c1-64); }

# template-fixture que espelha a árvore do template atual: código, deploy/, docs/producao/ e, de propósito, o que é do dono
make_template_aluno() {  # $1=dir
  local d="$1"; mkdir -p "$d/apps/api/src" "$d/deploy" "$d/docs/producao" "$d/tools" "$d/.github/workflows" \
    "$d/.engineering/memory" "$d/.engineering/roadmap" "$d/.engineering/state/instances/x" "$d/.engineering/jarvis" "$d/.claude"
  tgit init -q "$d"
  printf '# Base\n' > "$d/README.md"
  printf 'export const app = 1;\n' > "$d/apps/api/src/app.ts"
  printf '// legado: https://github.com/gabpitthan/saas-base-template e 77.216.220.186\nexport const x = 1;\n' > "$d/apps/api/src/legado.ts"
  printf '#!/bin/sh\necho deploy\n' > "$d/deploy/deploy.sh"; chmod +x "$d/deploy/deploy.sh"
  printf 'guia de produção\n' > "$d/docs/producao/README.md"
  printf '# progresso do DONO\nEtapa 99\n' > "$d/docs/progresso.md"
  printf 'DB_PASSWORD=CHANGE_ME\n' > "$d/.env.deploy.example"
  printf 'DATABASE_URL=postgres://app:CHANGE_ME@127.0.0.1:5432/app\n' > "$d/.env.example"
  printf 'name: ci\n' > "$d/.github/workflows/ci.yml"
  printf 'x\n' > "$d/tools/jarvis-coord.py"
  printf '# JARVIS BOOT do dono\nver /home/gabriel/x\n' > "$d/CLAUDE.md"; printf '# AGENTS do dono\n' > "$d/AGENTS.md"
  printf 'missão do dono em 77.216.220.186\n' > "$d/.engineering/memory/MISSION.md"
  printf 'backlog usekonnex\n' > "$d/.engineering/roadmap/PRODUCT_BACKLOG.md"
  printf 'estado\n' > "$d/.engineering/state/instances/x/MISSION.md"
  printf 'politica\n' > "$d/.engineering/jarvis/JARVIS_CORE.md"
  printf 'state/\njarvis\n' > "$d/.engineering/.gitignore"
  printf '{}\n' > "$d/.claude/settings.local.json"
  printf '{"schema":1,"profile":"aluno","include":[".env.example",".env.deploy.example","README.md","apps/","deploy/","docs/",".github/","tools/","CLAUDE.md","AGENTS.md",".engineering/",".claude/"],"exclude":["tools/jarvis-coord.py"]}\n' > "$d/template.manifest.json"
  tgit -C "$d" add -A -f && tgit -C "$d" commit -q -m init
  tgit -C "$d" remote add origin https://github.com/gabpitthan/saas-base-template.git
}
gen_aluno() {  # $1=dest [args extras]; template em $T/tpl
  local dest="$1"; shift
  run_j new "$dest" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" "$@"
}

t_A01_perfil_aluno_carrega_o_modulo() {
  local p="$T/j/profiles/aluno"
  [[ -d "$p" && ! -L "$p" ]] || fail_msg "profiles/aluno deve ser cópia real" || return 1
  assert_file "$p/modules/aluno.md" && assert_file "$p/JARVIS_CORE.md" && assert_file "$p/BOOTLOADER.md" && assert_file "$p/GUIA_DO_ALUNO.md" || return 1
  assert_grep "$p/runtime/MODULE_ROUTER.md" 'modules/aluno.md' || return 1     # ligado no roteador do perfil
  assert_grep "$p/BOOTLOADER.md" '.engineering/jarvis/modules/aluno.md' || return 1  # e no bootloader
  assert_nogrep "$T/j/engineering-os/runtime/MODULE_ROUTER.md" 'modules/aluno.md' || return 1  # o producao não conhece o aluno
  [[ ! -e "$T/j/engineering-os/modules/aluno.md" ]] || fail_msg "aluno.md vazou para o producao" || return 1
  bash "$T/j/profiles/build-aluno.sh" --check >"$T/out" 2>"$T/err" || fail_msg "profiles/aluno diverge de engineering-os: $(head -c 300 "$T/err")"
}
t_A02_modulo_cobre_as_regras_do_perfil() {
  local m="$T/j/profiles/aluno/modules/aluno.md" k
  for k in 'docs/progresso.md' 'docs/depois.md' '§102' '§128' 'UMA pergunta por vez' 'não sei' 'autorrevisão' 'SOLO' 'docs/base-do-template.md' \
           'backup' 'logs' 'nunca apague' 'modules/operations.md' 'modules/security.md' 'Vou parar|vou parar' 'onde eu parei'; do
    grep -qiE -- "$k" "$m" || fail_msg "módulo aluno sem: $k" || return 1
  done
  [[ "$(grep -c 'Secrets & credentials' "$m")" -ge 1 && "$(grep -c 'Never simulate success' "$m")" -eq 0 ]] || fail_msg "módulo aluno deve apontar, não copiar, as regras de operations/security" || return 1
  # regra única: o bootloader e o guia apontam para o módulo, não repetem o texto das regras
  assert_nogrep "$T/j/profiles/aluno/BOOTLOADER.md" 'UMA pergunta por vez' && assert_nogrep "$T/j/profiles/aluno/GUIA_DO_ALUNO.md" '§128'
}
t_A03_producao_intacto() {
  mkdir -p "$T/x"; local before after sym
  before="$(tree_hash "$T/j/engineering-os")"
  make_template_aluno "$T/tpl"; gen_aluno "$T/o1"; assert_rc 0 || return 1
  bash "$T/j/profiles/build-aluno.sh" >/dev/null 2>&1 || fail_msg "build-aluno falhou" || return 1
  run_j profiles; assert_rc 0 || return 1
  after="$(tree_hash "$T/j/engineering-os")"
  [[ "$before" == "$after" ]] || fail_msg "engineering-os mudou (producao não pode mudar)" || return 1
  sym="$(readlink "$T/j/profiles/producao" 2>/dev/null || true)"
  [[ -z "$sym" || "$sym" == "$T/j/engineering-os" ]] || fail_msg "symlink do producao mudou: $sym" || return 1
  # e na árvore real deste repositório: engineering-os é idêntico ao da base desta branch
  if git -C "$ROOT" cat-file -e f4bf58b 2>/dev/null; then
    git -C "$ROOT" diff --quiet f4bf58b -- engineering-os || fail_msg "engineering-os difere da base f4bf58b"
  else echo "    base f4bf58b ausente: parte 'árvore real' NOT EXECUTED" >> "$T/.note"; fi
}
t_A04_new_aluno_gera_projeto_limpo() {
  make_template_aluno "$T/tpl"; gen_aluno "$T/o1"; assert_rc 0 || return 1   # perfil vem do manifesto (profile: aluno)
  local o="$T/o1"
  [[ -d "$o/.engineering/jarvis" && ! -L "$o/.engineering/jarvis" ]] || fail_msg "política deve ser cópia, não symlink" || return 1
  diff -r "$T/j/profiles/aluno" "$o/.engineering/jarvis" >/dev/null || fail_msg "política copiada difere do perfil aluno" || return 1
  assert_file "$o/.engineering/jarvis/modules/aluno.md" || return 1
  assert_nofile "$o/.engineering/memory" && assert_nofile "$o/.engineering/roadmap" && assert_nofile "$o/.engineering/state" || return 1
  assert_nofile "$o/AGENTS.md" && assert_nofile "$o/.claude" && assert_nofile "$o/tools/jarvis-coord.py" || return 1
  cmp -s "$T/j/profiles/aluno/BOOTLOADER.md" "$o/CLAUDE.md" || fail_msg "CLAUDE.md não veio do bootloader do perfil" || return 1
  assert_nogrep "$o/CLAUDE.md" 'MISSION' && assert_nogrep "$o/CLAUDE.md" 'BOARD' && assert_nogrep "$o/CLAUDE.md" 'DELIVERY_QUALITY' || return 1
  assert_grep "$o/docs/progresso.md" 'Etapa 01 — não iniciada' && assert_nogrep "$o/docs/progresso.md" 'Etapa 99' || return 1
  assert_file "$o/docs/depois.md" || return 1
  assert_file "$o/deploy/deploy.sh" && assert_file "$o/docs/producao/README.md" && assert_file "$o/.env.deploy.example" || return 1  # o template em si vem
  [[ -x "$o/deploy/deploy.sh" ]] || fail_msg "modo executável perdido" || return 1
  # versionável: a política vai ao Git; o estado privado não
  [[ -n "$(tgit -C "$o" ls-files .engineering/jarvis/modules/aluno.md)" ]] || fail_msg "política não está versionada" || return 1
  mkdir -p "$o/.engineering/state/instances/y"; printf 'x\n' > "$o/.engineering/state/instances/y/MISSION.md"
  tgit -C "$o" check-ignore -q .engineering/state/instances/y/MISSION.md || fail_msg "state/ deve ser ignorado" || return 1
  rm -rf "$o/.engineering/state"
  # 1 commit, sem histórico do template, árvore limpa; não registra nada no workspace do aluno
  [[ "$(tgit -C "$o" log --oneline | wc -l)" -eq 1 ]] || fail_msg "esperava 1 commit" || return 1
  [[ -z "$(tgit -C "$o" status --porcelain)" ]] || fail_msg "árvore suja: $(tgit -C "$o" status --porcelain | head -3)" || return 1
  [[ ! -s "$T/ws/projects" ]] || fail_msg "new --profile aluno não deve registrar no workspace do dono"
  assert_grep "$o/.template-manifest.json" '"profile": "aluno"' && assert_grep "$o/.template-manifest.json" '"path": "CLAUDE.md"' \
    && assert_grep "$o/.template-manifest.json" '"path": "docs/progresso.md"'
}
t_A05_new_aluno_sem_dados_do_dono() {
  make_template_aluno "$T/tpl"; gen_aluno "$T/o1"; assert_rc 0 || return 1
  local hits all other; all="$(cd "$T/o1" && grep -rIlE "$OWNER_RE" . --exclude-dir=.git 2>/dev/null | LC_ALL=C sort)"
  # nome do repositório de origem do template não vai para o projeto do aluno
  assert_nogrep "$T/o1/.template-manifest.json" 'gabpitthan' || return 1
  tgit -C "$T/o1" log -1 --format=%B | grep -qE "$OWNER_RE" && { fail_msg "commit inicial cita dados do dono"; return 1; }
  # sobra só o CÓDIGO do template que a integração ainda vai limpar (apps/); tudo fora disso = 0
  other="$(printf '%s\n' "$all" | grep -v '^./apps/' || true)"
  [[ -z "$other" ]] || fail_msg "dados do dono fora do código do template: $other" || return 1
  printf '    sobra do código do template (a integração limpa): %s\n' "$(printf '%s' "$all" | tr '\n' ' ')" >> "$T/.note"
  [[ "$all" == "./apps/api/src/legado.ts" ]] || fail_msg "lista de sobras inesperada: $all"
}
t_A06_new_aluno_flag_e_recusas() {
  make_template_aluno "$T/tpl"
  # perfil não precisa vir do manifesto: --profile aluno também funciona com manifesto legado em texto
  tgit -C "$T/tpl" rm -q template.manifest.json && printf 'README.md\napps/\n' > "$T/tpl/template.manifest" && tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m legado
  gen_aluno "$T/o1" --profile aluno; assert_rc 0 || return 1
  assert_file "$T/o1/.engineering/jarvis/modules/aluno.md" && assert_nofile "$T/o1/.engineering/memory" || return 1
  # perfil aluno symlink (ou ausente) é recusado: tem de ser cópia real versionada
  rm -rf "$T/j/profiles/aluno" && ln -s "$T/j/engineering-os" "$T/j/profiles/aluno"
  gen_aluno "$T/o2" --profile aluno; assert_new_refused && assert_nofile "$T/o2" || return 1
  # add --profile aluno não instala política "ligada" (symlink): só o new
  rm -f "$T/j/profiles/aluno"; mkdir -p "$T/p"
  run_j add "$T/p" --profile aluno; assert_rc_ne0 && assert_grep "$T/err" "jarvis new"
}
t_A07_new_aluno_mantem_a_deny_list_do_resto() {
  make_template_aluno "$T/tpl"
  mkdir -p "$T/tpl/apps/x/.engineering/state"; printf 'x\n' > "$T/tpl/apps/x/.engineering/state/a"
  printf 'x\n' > "$T/tpl/apps/api/chave.pem"
  tgit -C "$T/tpl" add -A -f && tgit -C "$T/tpl" commit -q -m ruim
  gen_aluno "$T/o1"; assert_new_refused && assert_nofile "$T/o1" && assert_grep "$T/err" "chave.pem" && assert_grep "$T/err" "apps/x/.engineering/state/a"
}
t_A08_env_modelo_permitido_so_com_example() {
  make_template_aluno "$T/tpl"; printf 'X=1\n' > "$T/tpl/.env.deploy"; tgit -C "$T/tpl" add -A -f && tgit -C "$T/tpl" commit -q -m env
  gen_aluno "$T/o1"; assert_new_refused && assert_grep "$T/err" ".env.deploy: arquivo proibido"
}
t_A09_politica_do_perfil_passa_nos_checks() {
  local c; for c in index parity boot; do
    python3 -I "$ROOT/tests/check_policy.py" "$c" "$T/j/profiles/aluno" >"$T/out" 2>&1 || fail_msg "check_policy $c em profiles/aluno: $(head -c 300 "$T/out")" || return 1
  done
}
t_A10_up_duplo_cria_sessao_com_2_panes() {
  local rt; rt="$(type -P tmux)" || return 77
  rm -f "$T/bin/tmux"; ln -s "$rt" "$T/bin/tmux"
  mkdir -p "$T/tm" "$T/p/.engineering/jarvis"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/claude.$$.args"\nsleep 120\n' "$T" > "$T/bin/claude"; chmod +x "$T/bin/claude"
  local sock="jarvis-teste-$$-$RANDOM" sess rc=0 panes; export TMUX_TMPDIR="$T/tm"   # servidor tmux só deste teste (socket -L próprio); nunca a sessão do lead
  duplo() { env -i HOME="$T/home" JARVIS_WORKSPACE="$T/ws" PATH="$T/bin" LANG=C.UTF-8 TMUX_TMPDIR="$T/tm" JARVIS_TMUX_SOCKET="$sock" JARVIS_NO_ATTACH=1 \
              bash "$T/j/workspace/jarvis" "$@" >"$T/out" 2>"$T/err"; }
  duplo up "$T/p" --duplo; rc=$?
  sess="$(session_name_for p)"
  panes="$("$rt" -L "$sock" list-panes -t "=$sess:duplo" -F '#{pane_id}' 2>/dev/null | wc -l)"
  sleep 1
  local args; args="$(cat "$T"/claude.*.args 2>/dev/null)"
  # idempotente: repetir não cria mais panes
  duplo up "$T/p" --duplo; local rc2=$?
  local panes2; panes2="$("$rt" -L "$sock" list-panes -t "=$sess:duplo" -F '#{pane_id}' 2>/dev/null | wc -l)"
  "$rt" -L "$sock" kill-server >/dev/null 2>&1 || true
  [[ $rc -eq 0 && $rc2 -eq 0 ]] || fail_msg "up --duplo rc=$rc/$rc2: $(head -c 300 "$T/err")" || return 1
  [[ "$panes" -eq 2 && "$panes2" -eq 2 ]] || fail_msg "esperava 2 panes, vieram $panes/$panes2" || return 1
  grep -qx -- '--model' <<<"$args" && grep -qx opus <<<"$args" && grep -qx sonnet <<<"$args" || fail_msg "faltou --model opus/sonnet: $args" || return 1
  grep -q 'send-keys' <<<"$args" && grep -q "$sess" <<<"$args" || fail_msg "instrução do condutor sem send-keys/sessão"
}
session_name_for() { printf '%s' "$1"; }
t_A11_up_simples_continua_o_padrao() {
  mkdir -p "$T/p/.engineering/jarvis"; stub_cli claude
  JARVIS_NO_ATTACH=1 run_j up "$T/p"; assert_rc 0 || return 1
  assert_grep "$T/tmux.log" "new-window -t =p: -n claude" && assert_nogrep "$T/tmux.log" "split-window"
}
t_A12_up_duplo_exige_claude() {
  mkdir -p "$T/p/.engineering/jarvis"; stub_cli claude codex
  run_j up "$T/p" codex --duplo; assert_rc_ne0 && assert_grep "$T/err" "--duplo"
}

# ---------------------------------------------------------------- S: política (estático)
S_FILES_CANON=(CLAUDE.md engineering-os/JARVIS_CORE.md engineering-os/runtime/MODULE_ROUTER.md
  engineering-os/runtime/SPEC_LOOKUP_PROTOCOL.md engineering-os/adapters/AGENTS.md.example
  engineering-os/adapters/CLAUDE.md.example engineering-os/adapters/GEMINI.md.example
  engineering-os/adapters/GENERIC_AGENT_BOOT.md engineering-os/BOOTSTRAP_PROMPT.txt engineering-os/README.md)
t_S01_sem_dados_de_host() {
  local hits; hits="$(cd "$T/j" && grep -rnE "$HOST_STRINGS" --exclude='*.zip' . 2>/dev/null | cut -c1-120)"
  [[ -z "$hits" ]] || fail_msg "strings de host:"$'\n'"$hits"
}
t_S02_estado_vivo_fora_dos_gabaritos() {
  # instrução de escrever no gabarito = verbo + caminho runtime/*_STATE sem dizer que é gabarito/template
  local f hits
  hits="$(cd "$T/j" && grep -rnPi "(maintain|mantenha|initialize|preencha|registre cobertura em)((?!gabarito|template)[^.])*runtime/(SWARM_STATE|POLICY_COVERAGE|ROUTING_STATE|ACTIVE_MISSION)" . --include='*.md' --include='*.txt' --include='*.example' 2>/dev/null)"
  [[ -z "$hits" ]] || fail_msg "instrução de escrever em runtime/:"$'\n'"$hits" || return 1
  for f in "${S_FILES_CANON[@]}"; do
    assert_grep "$T/j/$f" "são gabaritos read-only; estado vivo em \`.engineering/state/instances/<id>/\` (privado) e \`.engineering/state/board/\` (compartilhado)" || return 1
  done
}
t_S03_index_bate_com_spec() {
  python3 -I "$ROOT/tests/check_policy.py" index "$T/j/engineering-os" >"$T/out" 2>&1 || fail_msg "$(tail -5 "$T/out")"
}
t_S04_core_e_copia_fiel_da_spec() {
  python3 -I "$ROOT/tests/check_policy.py" parity "$T/j/engineering-os" >"$T/out" 2>&1 || fail_msg "$(head -12 "$T/out")"
}
t_S05_sem_referencia_quebrada() {
  assert_nogrep "$T/j/engineering-os/modules/code_health.md" "fail-closed rule in the Core"
}
t_S06_precedencia_unica_seguranca_no_topo() {
  local core="$T/j/engineering-os/JARVIS_CORE.md" spec="$T/j/engineering-os/ENGINEERING_OS_SPEC.md"
  assert_nogrep "$core" "segurança e integridade > intenção explícita" || return 1
  local f; for f in "$core" "$spec"; do
    grep -qE '^1\. SAFETY / DATA INTEGRITY / SECURITY / PRIVACY / TENANT ISOLATION$' "$f" || fail_msg "§81 item 1 sem segurança em ${f##*/}" || return 1
    grep -qE '^2\. EXPLICIT USER INTENT$' "$f" || fail_msg "§81 item 2 em ${f##*/}" || return 1
  done
}
t_S07_tags_do_index() {
  local idx="$T/j/engineering-os/ENGINEERING_OS_INDEX.md" s
  for s in "MULTI-TENANCY" "SECRETS" "CREDENTIAL BROKER MODEL"; do
    grep -E "\| $s \|" "$idx" | grep -q SECURITY || fail_msg "$s sem tag SECURITY" || return 1; done
  grep -E '\| DOCKER \|' "$idx" | grep -q OPERATIONS || fail_msg "DOCKER sem OPERATIONS" || return 1
  if grep -E '\| DOCKER \|' "$idx" | grep -q DOCUMENTATION; then fail_msg "DOCKER ainda DOCUMENTATION"; fi
}
t_S08_fixtures_de_eval() {
  local i f
  for i in 1 2 3 4 5 6 7 8; do
    f="$(ls "$T/j/engineering-os/evals/E-N$i-"*.md 2>/dev/null | head -1)"
    [[ -n "$f" ]] || fail_msg "fixture E-N$i ausente" || return 1
    for h in "## PROMPT" "## EXPECTED" "## VERIFY" "STATUS:"; do assert_grep "$f" "$h" || return 1; done
  done
}
t_S09_capability_matrix_virou_gabarito() {
  assert_nofile "$T/j/engineering-os/runtime/CAPABILITY_MATRIX.md" && assert_file "$T/j/engineering-os/templates/CAPABILITY_MATRIX.md"
}
t_S10_auto_swarm_proporcional() {
  local core="$T/j/engineering-os/JARVIS_CORE.md"
  assert_grep "$core" "DEVE avaliar e distribuir nós READY independentes quando houver executor livre" \
    && assert_nogrep "$core" "DEVE distribuir frentes independentes" \
    && assert_nogrep "$T/j/engineering-os/modules/orchestration.md" "MUST proactively distribute"
}
t_S11_deploy_e_branch_remota_com_gate() {
  local core="$T/j/engineering-os/JARVIS_CORE.md"
  grep -E '^T0/T1 em UI/texto segue FAST-PATH' "$core" | grep -q "autorização" || fail_msg "fast-path sem gate de autorização" || return 1
  grep -E '^Higiene Pós-Deploy' "$core" | grep -q "mergead" || fail_msg "higiene sem checagem de merge"
}
t_S12_modulos_banco_e_seguranca() {
  local db="$T/j/engineering-os/modules/database.md" sec="$T/j/engineering-os/modules/security.md"
  assert_grep "$db" "DATABASE_URL" && assert_grep "$db" "PGHOST" && assert_grep "$db" "migrator" \
    && assert_grep "$sec" "tenant"
}

# ---------------------------------------------------------------- N10F: state-first e boot enxuto
# limite de regressão do boot: 70% do boot da base d0fc9c4 (83 979 B, método N10) = 58 785 B
BOOT_BYTES_MAX=58785
BOOT_STATE_RULE='PRIMEIRA ação de qualquer tarefa não trivial: grave `.engineering/state/instances/<id>/MISSION.md`'
BOOT_RESUME_RULE='Retomada ("continue"): leia primeiro `.engineering/state/instances/*/MISSION.md`'
t_S13_state_first_no_bootloader() {
  mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  local f
  for f in "$T/p/CLAUDE.md" "$T/j/CLAUDE.md" "$T/j/engineering-os/JARVIS_BOOT.md"; do
    assert_grep "$f" "$BOOT_STATE_RULE" && assert_grep "$f" "$BOOT_RESUME_RULE" || return 1
  done
  # a regra de estado vem ANTES de qualquer leitura de política no bootloader gerado
  local ls lp
  ls="$(grep -nF -- "$BOOT_STATE_RULE" "$T/p/CLAUDE.md" | head -1 | cut -d: -f1)"
  lp="$(grep -nE 'JARVIS_BOOT\.md|JARVIS_CORE\.md' "$T/p/CLAUDE.md" | head -1 | cut -d: -f1)"
  [[ -n "$ls" && -n "$lp" && "$ls" -lt "$lp" ]] || fail_msg "state-first ($ls) não precede a leitura da política ($lp)"
}
t_S14_template_mission() {
  local m="$T/j/engineering-os/templates/MISSION.md" h
  assert_file "$m" || return 1
  for h in "PEDIDO DO USUÁRIO (intenção, sem segredos)" "PLANO" "PRÓXIMO PASSO" "ARQUIVOS TOCADOS" "STATUS"; do
    assert_grep "$m" "$h" || return 1; done
}
t_S15_add_cria_diretorio_de_instancias() {
  mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  [[ -d "$T/p/.engineering/state/instances" ]] || fail_msg "state/instances ausente após add" || return 1
  assert_grep "$T/p/.engineering/.gitignore" "state/"
}
t_S16_boot_enxuto() {
  mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  local e="$T/j/engineering-os" n
  assert_file "$e/JARVIS_BOOT.md" || return 1
  n="$(cat "$T/p/CLAUDE.md" "$e/JARVIS_BOOT.md" "$e/runtime/MODULE_ROUTER.md" | wc -c)"
  [[ "$n" -le "$BOOT_BYTES_MAX" ]] || fail_msg "boot = $n B > limite $BOOT_BYTES_MAX B" || return 1
  # Core/Index/Spec deixam de ser leitura integral obrigatória no boot
  local f; for f in "$T/p/CLAUDE.md" "$T/j/CLAUDE.md" "$e/JARVIS_BOOT.md" "$e/runtime/MODULE_ROUTER.md"; do
    if grep -nE '(JARVIS_CORE|ENGINEERING_OS_INDEX)\.md.{0,6}(por completo|inteiro)|leia .{0,40}(JARVIS_CORE|ENGINEERING_OS_INDEX)\.md` por completo' "$f"; then
      fail_msg "${f#"$T"/} ainda manda ler Core/Index inteiros"; return 1; fi
  done
  echo "    boot = $n B (limite $BOOT_BYTES_MAX)" > "$T/.note"
}
t_S17_boot_tem_81_integral() {
  python3 -I "$ROOT/tests/check_policy.py" boot "$T/j/engineering-os" >"$T/out" 2>&1 || fail_msg "$(head -12 "$T/out")"
}

# ---------------------------------------------------------------- N7F: achados da revisão N7R
# J21/J22 (H1): symlinks dentro de .engineering não podem redirecionar escritas
t_J21_engineering_symlink_recusado() {
  local before after
  before="$(cd "$T/j" && find . -path ./profiles -prune -o -print | sort)"
  mkdir -p "$T/p"; ln -s "$T/j/engineering-os" "$T/p/.engineering"
  run_j add "$T/p"; assert_rc_ne0 || return 1
  after="$(cd "$T/j" && find . -path ./profiles -prune -o -print | sort)"
  [[ "$before" == "$after" ]] || fail_msg "escreveu no Jarvis: $(diff <(echo "$before") <(echo "$after") | head -5)" || return 1
  [[ ! -s "$T/ws/projects" ]] || fail_msg "registrou: $(cat "$T/ws/projects")"
}
t_J22_state_symlink_recusado() {
  local x
  for x in state state/instances state/board .gitignore jarvis.lock; do
    cleanup_sandbox; new_sandbox
    mkdir -p "$T/p/.engineering/state" "$T/fora"
    [[ "$x" == state ]] && rmdir "$T/p/.engineering/state"
    ln -s "$T/fora" "$T/p/.engineering/$x"
    run_j add "$T/p"; assert_rc_ne0 || { fail_msg "caso $x"; return 1; }
    [[ -z "$(ls -A "$T/fora")" ]] || fail_msg "escreveu fora do projeto via $x: $(ls -A "$T/fora")" || return 1
  done
}
# J23/J24 (M1): marcadores no meio da linha não são bloco; bloco indentado é atualizado
t_J23_marcador_no_meio_da_linha_nao_e_bloco() {
  stub_cli claude; mkdir -p "$T/p"
  printf '# Projeto\nDocs: o bloco vai de `<!-- JARVIS:BEGIN ...` até `<!-- JARVIS:END -->`.\n' > "$T/p/CLAUDE.md"
  run_j add "$T/p"; assert_rc 0 || return 1
  assert_grep "$T/p/CLAUDE.md" "Docs: o bloco vai de" || return 1
  [[ "$(grep -c '^<!-- JARVIS:BEGIN' "$T/p/CLAUDE.md")" -eq 1 ]] || fail_msg "bloco gerenciado ausente/duplicado" || return 1
  assert_grep "$T/p/CLAUDE.md" "# JARVIS BOOT"
}
t_J24_bloco_indentado_e_atualizado() {
  stub_cli claude; mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  sed -i 's/^<!-- JARVIS/  <!-- JARVIS/' "$T/p/CLAUDE.md"
  run_j profile new lite; assert_rc 0 || return 1
  run_j add "$T/p" --profile lite; assert_rc 0 || return 1
  assert_grep "$T/p/CLAUDE.md" "profile=lite" || return 1
  [[ "$(grep -c 'JARVIS:BEGIN' "$T/p/CLAUDE.md")" -eq 1 ]] || fail_msg "blocos: $(grep -c 'JARVIS:BEGIN' "$T/p/CLAUDE.md")"
}
# J25 (M2): interrupção no meio do add não deixa lixo versionável e o add seguinte limpa
t_J25_interrupcao_sem_lixo_versionavel() {
  stub_cli claude
  local real_ln sig got; real_ln="$(readlink -f "$T/bin/ln")"
  for sig in KILL TERM; do
    rm -rf "$T/p"; mkdir -p "$T/p"; tgit -C "$T/p" init -q
    rm -f "$T/bin/ln"
    printf '#!/bin/sh\ncase "$*" in *".engineering/jarvis"*) kill -%s $PPID; sleep 1; exit 1;; esac\nexec %s "$@"\n' "$sig" "$real_ln" > "$T/bin/ln"
    chmod +x "$T/bin/ln"
    run_j add "$T/p"; assert_rc_ne0 || { fail_msg "$sig: add não foi interrompido"; return 1; }
    got="$(tgit -C "$T/p" status --porcelain --untracked-files=all | sed 's/^?? //' | LC_ALL=C sort | tr '\n' ' ')"
    [[ -z "$got" || "$got" == ".engineering/.gitignore " ]] || fail_msg "$sig: lixo versionável após interrupção: $got" || return 1
    rm -f "$T/bin/ln"; ln -s "$real_ln" "$T/bin/ln"
    run_j add "$T/p"; assert_rc 0 || return 1
    got="$(tgit -C "$T/p" status --porcelain --untracked-files=all | sed 's/^?? //' | LC_ALL=C sort | tr '\n' ' ')"
    [[ "$got" == ".engineering/.gitignore .engineering/jarvis.lock CLAUDE.md " ]] || fail_msg "$sig: após novo add: $got" || return 1
    [[ -z "$(find "$T/p" -name '.jarvis-add.*')" ]] || fail_msg "$sig: workdir não limpo: $(find "$T/p" -name '.jarvis-add.*')" || return 1
  done
}
# J26 (M5): nomes que sanitizam igual não podem dividir sessão tmux
t_J26_sessoes_tmux_distintas() {
  stub_cli claude; mkdir -p "$T/p1/a.b" "$T/p2/a_b"
  run_j add "$T/p1/a.b"; assert_rc 0 || return 1
  run_j add "$T/p2/a_b"; assert_rc 0 || return 1
  run_j up a.b claude; assert_rc 0 || return 1
  run_j up a_b claude; assert_rc 0 || return 1
  local s1 s2
  s1="$(grep '^new-session' "$T/tmux.log" | sed -n 1p | awk '{print $4}')"
  s2="$(grep '^new-session' "$T/tmux.log" | sed -n 2p | awk '{print $4}')"
  [[ -n "$s1" && -n "$s2" && "$s1" != "$s2" ]] || fail_msg "sessões iguais: '$s1' '$s2'" || return 1
  [[ "$s1$s2" != *.* ]] || fail_msg "nome com ponto: $s1 $s2"
}
# J27 (M6): dois add concorrentes com o mesmo nome: exatamente um vence
t_J27_add_concorrente_mesmo_nome() {
  mkdir -p "$T/x1/app" "$T/x2/app"
  local k r1 r2 p1 p2 lines
  for k in 1 2 3 4; do
    rm -rf "$T/ws" "$T/x1/app/.engineering" "$T/x2/app/.engineering" "$T/x1/app/CLAUDE.md" "$T/x2/app/CLAUDE.md"
    env -i HOME="$T/home" JARVIS_WORKSPACE="$T/ws" PATH="$T/bin" LANG=C.UTF-8 bash "$T/j/workspace/jarvis" add "$T/x1/app" >/dev/null 2>&1 & p1=$!
    env -i HOME="$T/home" JARVIS_WORKSPACE="$T/ws" PATH="$T/bin" LANG=C.UTF-8 bash "$T/j/workspace/jarvis" add "$T/x2/app" >/dev/null 2>&1 & p2=$!
    wait $p1; r1=$?; wait $p2; r2=$?
    lines="$(grep -c '^app|' "$T/ws/projects" 2>/dev/null)"
    [[ $(( (r1==0) + (r2==0) )) -eq 1 ]] || fail_msg "rodada $k: rc=$r1/$r2 (esperava exatamente um sucesso)" || return 1
    [[ "$lines" -eq 1 ]] || fail_msg "rodada $k: $lines linhas app" || return 1
    if [[ $r1 -eq 0 ]]; then assert_reg "app|$T/x1/app|producao" || return 1; assert_nofile "$T/x2/app/.engineering" || return 1
    else assert_reg "app|$T/x2/app|producao" || return 1; assert_nofile "$T/x1/app/.engineering" || return 1; fi
  done
}
# J28 (L1): sem flock não há lock: falha em vez de seguir sem proteção
t_J28_sem_flock_falha() {
  rm -f "$T/bin/flock"; mkdir -p "$T/p"; run_j add "$T/p"
  assert_rc_ne0 && assert_grep "$T/err" "flock" && assert_nofile "$T/p/.engineering"
}
# J29 (N4): `--` encerra opções (diretório que começa com '-')
t_J29_fim_de_opcoes() {
  stub_cli claude; mkdir -p "$T/-x"; cd "$T" || return 1
  run_j add --name dx -- -x; assert_rc 0 && assert_file "$T/-x/CLAUDE.md"
}
# G14 (H2): estado/política Jarvis aninhados em subprojeto abortam
t_G14_estado_aninhado_aborta() {
  local f
  for f in apps/web/.engineering/state/instances/x/notes.md apps/web/.engineering/jarvis/JARVIS_CORE.md apps/api/.engineering/jarvis.anterior-1/x.md; do
    cleanup_sandbox; new_sandbox
    make_template "$T/tpl"; printf 'apps/\n' >> "$T/tpl/template.manifest"
    mkdir -p "$T/tpl/$(dirname "$f")"; printf 'x\n' > "$T/tpl/$f"
    tgit -C "$T/tpl" add -f -A && tgit -C "$T/tpl" commit -q -m aninhado
    run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
    assert_new_refused || { fail_msg "caso $f"; return 1; }
    assert_nofile "$T/out1" || return 1
  done
}
# G15/G16 (H3): segredo em binário aborta; arquivo acima do limite só se declarado
t_G15_segredo_em_binario_aborta() {
  local k
  for k in pem akia; do
    cleanup_sandbox; new_sandbox; make_template "$T/tpl"
    { printf '\x89PNG\x00\x01\x02\x00junk\n'
      if [[ $k == pem ]]; then printf -- '-----BEGIN RSA PRIVATE KEY-----\nMIIE\n-----END RSA PRIVATE KEY-----\n'
      else printf 'AKIAABCDEFGHIJKLMNOP\x00\n'; fi; } > "$T/tpl/src/logo.png"
    tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m bin
    run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
    assert_new_refused || { fail_msg "caso $k"; return 1; }
    assert_nofile "$T/out1" || return 1
  done
}
t_G16_arquivo_grande_exige_declaracao() {
  make_template "$T/tpl"; head -c 6000000 /dev/zero > "$T/tpl/src/big.bin"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m big
  run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
  assert_new_refused || return 1; assert_nofile "$T/out1" || return 1; assert_grep "$T/err" "src/big.bin" || return 1
  printf 'large: src/big.bin\n' >> "$T/tpl/template.manifest"; tgit -C "$T/tpl" commit -qam large
  run_j new "$T/out2" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
  assert_rc 0 && assert_file "$T/out2/src/big.bin"
}
# G17 (M3): nenhum código do template roda durante a geração (fsmonitor, filtros, hooks)
t_G17_template_nao_executa_codigo() {
  make_template "$T/tpl"
  printf '* filter=evil\n' > "$T/tpl/.gitattributes"; printf '.gitattributes\n' >> "$T/tpl/template.manifest"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m attrs
  local pw="$T/PWNED"
  tgit -C "$T/tpl" config core.fsmonitor "touch $pw.fsmonitor; false"
  tgit -C "$T/tpl" config filter.evil.clean "touch $pw.clean; cat"
  tgit -C "$T/tpl" config filter.evil.smudge "touch $pw.smudge; cat"
  tgit -C "$T/tpl" config filter.evil.process "touch $pw.process"
  mkdir -p "$T/tpl/.git/hooks"; printf '#!/bin/sh\ntouch %s.hook\n' "$pw" > "$T/tpl/.git/hooks/post-checkout"; chmod +x "$T/tpl/.git/hooks/post-checkout"
  sleep 1; touch "$T/tpl/README.md" "$T/tpl/src/app.js"
  run_j new "$T/o1" --template "$T/tpl"
  run_j new "$T/o2" --template "$T/tpl" --ref "$(tgit -C "$T/tpl" -c core.fsmonitor=false rev-parse HEAD)"
  local hits; hits="$(ls "$T" | grep PWNED || true)"
  [[ -z "$hits" ]] || fail_msg "código do template executou: $hits" || return 1
  assert_file "$T/o2/README.md"
}
# G18/G19 (M4): credenciais que escapavam abortam; placeholders continuam aceitos
t_G18_credenciais_reais_abortam() {
  local c
  for c in 'DATABASE_URL=postgres://admin:changeme_Xq@db/app' 'REDIS_URL=redis://:hunter2hunter2@cache:6379' \
           'VAPID_PRIVATE_KEY=Xk3jd9sLq0pWzR7vTn2aB5cE8fG1hJ4kL6mN9oP2qR4' \
           'JWT_SECRET=4f9a8b7c6d5e4f3a2b1c0d9e8f7a6b5c4d3e2f1a0b9c8d7e6f5a4b3c2d1e0f9a' \
           'STRIPE_KEY=sk_test_51HxYzABCDEFGHIJKLMNOPQRSTUV' 'SESSION_SECRET="s3cr3t-valor-real-123456"'; do
    cleanup_sandbox; new_sandbox; make_template "$T/tpl"
    printf '%s\n' "$c" > "$T/tpl/src/config.txt"; tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m c
    run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
    assert_new_refused || { fail_msg "passou: $c"; return 1; }
    assert_nofile "$T/out1" || return 1
    assert_nogrep "$T/err" "hunter2" || return 1
  done
}
t_G19_placeholders_aceitos() {
  make_template "$T/tpl"
  printf '%s\n' 'JWT_SECRET=CHANGE_ME' 'VAPID_PRIVATE_KEY=' 'SESSION_SECRET=""' 'API_SECRET=<gerado-no-setup>' \
    'DATABASE_URL=postgres://${DB_USER}:${DB_PASSWORD}@127.0.0.1/app' 'X=postgres://user:<senha>@localhost/app' \
    'Y=postgres://app:password@localhost/app' 'Z=postgres://app:changeme@localhost/app' > "$T/tpl/src/example.env.txt"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m ex
  run_j new "$T/out1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"
  assert_rc 0 && assert_file "$T/out1/src/example.env.txt"
}
# G20 (L2): staging órfão de execução morta é removido
t_G20_staging_orfao_removido() {
  make_template "$T/tpl"; local dead; sh -c 'exit 0' & dead=$!; wait $dead
  mkdir -p "$T/.jarvis-new.$dead.stale1/x"
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"; assert_rc 0 || return 1
  assert_nofile "$T/.jarvis-new.$dead.stale1"
}
# G21 (L3): template remoto aceita tag em --ref, como o local
t_G21_ref_tag_em_template_remoto() {
  make_template "$T/tpl"; local s1; s1="$(tpl_sha "$T/tpl")"; tgit -C "$T/tpl" tag v1
  printf 'v2\n' >> "$T/tpl/README.md"; tgit -C "$T/tpl" commit -qam v2
  run_j new "$T/o1" --template "file://$T/tpl" --ref v1; assert_rc 0 || return 1
  assert_grep "$T/o1/.template-manifest.json" "\"template_sha\": \"$s1\""
}
# G22 (N1): '..' só é proibido como componente
t_G22_manifest_ponto_ponto_so_como_componente() {
  make_template "$T/tpl"; printf 'x\n' > "$T/tpl/docs/foo..bar.md"; printf 'docs/foo..bar.md\n' >> "$T/tpl/template.manifest"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m dd
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"; assert_rc 0 || return 1
  assert_file "$T/o1/docs/foo..bar.md" || return 1
  printf 'docs/../x\n' >> "$T/tpl/template.manifest"; tgit -C "$T/tpl" commit -qam bad
  run_j new "$T/o2" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")"; assert_new_refused
}

# ---------------------------------------------------------------- N16: manifesto JSON, nome do produto, add integrado
# template FIXTURE pequeno com template.manifest.json (estrutura do saas-base-template, reduzida)
make_template_json() {  # $1=dir
  local d="$1"; mkdir -p "$d/apps/api/src" "$d/docs" "$d/dist" "$d/.local"
  tgit init -q "$d"
  printf '# saas-base\n\nBase SaaS multi-tenant.\n' > "$d/README.md"
  printf '{\n  "name": "saas-base",\n  "description": "Base SaaS multi-tenant"\n}\n' > "$d/package.json"
  printf '{\n  "name": "@saas-base/api"\n}\n' > "$d/apps/api/package.json"
  printf "export const DEFAULTS = {\n  productName: 'Base SaaS',\n};\n" > "$d/apps/api/src/customization.ts"
  printf 'o pacote saas-base é citado aqui e não é placeholder declarado\n' > "$d/docs/notas.md"
  printf 'ignore-scripts=true\nsave-exact=true\n' > "$d/.npmrc"
  printf 'build\n' > "$d/dist/app.js"; printf 'local\n' > "$d/.local/x.txt"
  cat > "$d/template.manifest.json" <<'EOF'
{
  "schema": 1,
  "product": {
    "slug": {"default": "saas-base"},
    "name": {"default": "Base SaaS"}
  },
  "include": ["README.md", "package.json", ".npmrc", "apps/", "docs/", "dist/", ".local/"],
  "exclude": ["dist/", ".local/", "node_modules/", "generated/", "backups/", ".env"],
  "replacements": [
    {"file": "package.json", "literal": "\"name\": \"saas-base\"", "with": "\"name\": \"{{slug}}\"", "count": 1},
    {"file": "apps/api/package.json", "literal": "\"@saas-base/api\"", "with": "\"@{{slug}}/api\"", "count": 1},
    {"file": "README.md", "literal": "# saas-base", "with": "# {{name}}", "count": 1},
    {"file": "apps/api/src/customization.ts", "literal": "productName: 'Base SaaS'", "with": "productName: '{{name}}'", "count": 1}
  ],
  "post_generate": {
    "commands": ["npm ci --ignore-scripts"],
    "user_steps": ["npm run setup"]
  }
}
EOF
  tgit -C "$d" add -A && tgit -C "$d" commit -q -m init
}
t_G23_manifest_json_gera_com_nome_do_produto() {
  make_template_json "$T/tpl"; local sha; sha="$(tpl_sha "$T/tpl")"
  run_j new "$T/meu" --template "$T/tpl" --ref "$sha" --name meu-app --product-name "Meu App"; assert_rc 0 || return 1
  local o="$T/meu"
  assert_grep "$o/package.json" '"name": "meu-app"' && assert_grep "$o/apps/api/package.json" '"@meu-app/api"' \
    && assert_grep "$o/README.md" "# Meu App" && assert_grep "$o/apps/api/src/customization.ts" "productName: 'Meu App'" || return 1
  # só placeholders declarados: texto livre e campos não declarados ficam intactos
  assert_grep "$o/docs/notas.md" "o pacote saas-base é citado" && assert_grep "$o/package.json" '"description": "Base SaaS multi-tenant"' \
    && assert_grep "$o/README.md" "Base SaaS multi-tenant." || return 1
  # exclusões do manifesto não são copiadas
  assert_nofile "$o/dist" && assert_nofile "$o/.local" || return 1
  assert_file "$o/.npmrc" || return 1
  local m="$o/.template-manifest.json"
  python3 -I -m json.tool "$m" >/dev/null 2>&1 || fail_msg ".template-manifest.json não é JSON válido" || return 1
  assert_grep "$m" '"product": {"slug": "meu-app", "name": "Meu App"}' && assert_grep "$m" '"manifest_source": "template"' \
    && assert_grep "$m" '"npm ci --ignore-scripts"' && assert_grep "$m" '"npm run setup"' || return 1
  local h; h="$(sha256sum "$o/package.json" | cut -d' ' -f1)"; assert_grep "$m" "\"path\": \"package.json\", \"sha256\": \"$h\"" || return 1
  # jarvis add integrado; 1 commit; árvore limpa
  assert_grep "$o/CLAUDE.md" "<!-- JARVIS:BEGIN" && assert_file "$o/.engineering/jarvis.lock" && assert_reg "meu-app|$o|producao" || return 1
  [[ "$(tgit -C "$o" log --oneline | wc -l)" -eq 1 ]] || fail_msg "histórico: $(tgit -C "$o" log --oneline)" || return 1
  [[ -z "$(tgit -C "$o" status --porcelain)" ]] || fail_msg "árvore suja: $(tgit -C "$o" status --porcelain)" || return 1
  assert_grep "$T/out" "npm ci --ignore-scripts" && assert_grep "$T/out" "npm run setup"
}
t_G32_proximos_passos_citam_npm_run_local_so_se_o_template_tem() {
  # sem os scripts no package.json: nenhuma menção (não acopla ao template)
  make_template_json "$T/tpl"
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_rc 0 || return 1
  assert_grep "$T/out" "próximos passos" && assert_nogrep "$T/out" "npm run local" && assert_nogrep "$T/out" "admin:local" || return 1
  # com `local`: cita; com `admin:local` também
  printf '{\n  "name": "saas-base",\n  "description": "Base SaaS multi-tenant",\n  "scripts": {"local": "echo x", "admin:local": "echo y"}\n}\n' > "$T/tpl/package.json"
  tgit -C "$T/tpl" commit -qam scripts
  run_j new "$T/o2" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_rc 0 || return 1
  assert_grep "$T/out" "npm run local" && assert_grep "$T/out" "npm run admin:local -- seu@email.com" || return 1
  # só `local`: não promete admin:local
  printf '{\n  "name": "saas-base",\n  "description": "Base SaaS multi-tenant",\n  "scripts": {"local": "echo x"}\n}\n' > "$T/tpl/package.json"
  tgit -C "$T/tpl" commit -qam so-local
  run_j new "$T/o3" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_rc 0 || return 1
  assert_grep "$T/out" "npm run local" && assert_nogrep "$T/out" "admin:local"
}
t_G24_placeholder_com_contagem_diferente_aborta() {
  make_template_json "$T/tpl"
  printf '# saas-base\n' >> "$T/tpl/README.md"; tgit -C "$T/tpl" commit -qam drift
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --name meu-app --product-name "Meu App"
  assert_new_refused && assert_nofile "$T/o1" && assert_grep "$T/err" "README.md"
}
t_G25_nome_invalido_aborta() {
  make_template_json "$T/tpl"; local sha n; sha="$(tpl_sha "$T/tpl")"
  for n in "Meu-App" "a" "x;rm" "../x"; do
    run_j new "$T/o1" --template "$T/tpl" --ref "$sha" --name "$n" --product-name "Ok"
    assert_new_refused && assert_nofile "$T/o1" || return 1; done
  for n in "Meu'App" 'Meu"App' 'a\b' 'X' 'Meu <App>' "$(printf 'a%.0s' {1..41})"; do
    run_j new "$T/o1" --template "$T/tpl" --ref "$sha" --name meu-app --product-name "$n"
    assert_new_refused && assert_nofile "$T/o1" || return 1; done
}
t_G26_npmrc_so_sem_credencial() {
  make_template_json "$T/tpl"
  printf '//registry.npmjs.org/:_authToken=abcdef0123456789abcdef\n' >> "$T/tpl/.npmrc"; tgit -C "$T/tpl" commit -qam tok
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --name meu-app --product-name "Meu App"
  assert_new_refused && assert_nofile "$T/o1" && assert_grep "$T/err" ".npmrc"
}
t_G27_manifesto_externo_quando_template_nao_tem() {
  make_template_json "$T/tpl"; cp "$T/tpl/template.manifest.json" "$T/ext.json"
  tgit -C "$T/tpl" rm -q template.manifest.json && tgit -C "$T/tpl" commit -q -m sem
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --name meu-app --product-name "Meu App"
  assert_new_refused && assert_nofile "$T/o1" || return 1
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --manifest "$T/ext.json" --name meu-app --product-name "Meu App"
  assert_rc 0 && assert_grep "$T/o1/package.json" '"name": "meu-app"' && assert_grep "$T/o1/.template-manifest.json" '"manifest_source": "external"'
}
t_G28_legado_recusa_nome_sem_placeholders_e_no_add() {
  make_template "$T/tpl"; local sha; sha="$(tpl_sha "$T/tpl")"
  run_j new "$T/o1" --template "$T/tpl" --ref "$sha" --name meu-app; assert_new_refused && assert_nofile "$T/o1" || return 1
  run_j new "$T/o2" --template "$T/tpl" --ref "$sha" --no-add; assert_rc 0 && assert_nofile "$T/o2/CLAUDE.md" || return 1
  run_j new "$T/o3" --template "$T/tpl" --ref "$sha"; assert_rc 0 && assert_file "$T/o3/CLAUDE.md"
}
# G29: interpolação JS inteira na senha da URL é código, não segredo; literal curto em código continua abortando
t_G29_interpolacao_js_aceita_literal_curto_aborta() {
  make_template_json "$T/tpl"
  printf 'const u = `postgresql://${db}_${role}:${encodeURIComponent(env[`DB_PASSWORD_${r}`])}@${h}:5432/${db}`;\n' > "$T/tpl/apps/api/src/db.ts"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m interp
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_rc 0 || return 1
  printf "const x = 'postgresql://app:x1@db.interno:5432/app';\n" > "$T/tpl/apps/api/src/db.ts"; tgit -C "$T/tpl" commit -qam curto
  run_j new "$T/o2" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add
  assert_new_refused && assert_nofile "$T/o2"
}
fp() { printf '%s' "$1" | sha256sum | cut -c1-64; }   # fingerprint de credencial (sha256 do valor)
# G30: credencial FALSA em arquivo de teste só passa com isenção declarada (arquivo de teste + contagem + pin);
# padrões fortes nunca são isentáveis
t_G30_isencao_de_fixture_de_teste_com_contagem() {
  make_template_json "$T/tpl"; mkdir -p "$T/tpl/apps/api/test"
  printf "const A = 'postgresql://u_runtime:x1@127.0.0.1:5432/app';\nconst B = 'postgresql://u:SEGREDO@127.0.0.1/outro';\n" > "$T/tpl/apps/api/test/env.spec.ts"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m fx
  local mf="$T/tpl/template.manifest.json"
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused || return 1
  python3 -I - "$mf" 2 apps/api/test/env.spec.ts "$(fp x1)" "$(fp SEGREDO)" <<'EOF' || return 1
import json, sys
d = json.load(open(sys.argv[1])); d["secret_scan_exempt"] = [{"file": sys.argv[3], "count": int(sys.argv[2]), "reason": "fixture", "fingerprints": sys.argv[4:]}]
json.dump(d, open(sys.argv[1], "w"), indent=2)
EOF
  tgit -C "$T/tpl" commit -qam ok2
  run_j new "$T/o2" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_rc 0 || return 1
  grep -q '"secret_scan_exempt"' "$T/o2/.template-manifest.json" || fail_msg "isenção não registrada no manifest gerado" || return 1
  # contagem diferente (template ganhou mais uma credencial) -> aborta
  printf "const C = 'postgresql://u:outra@127.0.0.1/x';\n" >> "$T/tpl/apps/api/test/env.spec.ts"; tgit -C "$T/tpl" commit -qam mais
  run_j new "$T/o3" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused && assert_nofile "$T/o3" || return 1
  # isenção para arquivo que não é de teste -> manifesto recusado
  python3 -I - "$mf" 1 apps/api/src/customization.ts "$(fp x1)" <<'EOF' || return 1
import json, sys
d = json.load(open(sys.argv[1])); d["secret_scan_exempt"] = [{"file": sys.argv[3], "count": int(sys.argv[2]), "reason": "x", "fingerprints": sys.argv[4:]}]
json.dump(d, open(sys.argv[1], "w"), indent=2)
EOF
  tgit -C "$T/tpl" checkout -q HEAD~1 -- apps/api/test/env.spec.ts; tgit -C "$T/tpl" commit -qam naoteste
  run_j new "$T/o4" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused && assert_nofile "$T/o4" || return 1
  # padrão forte num arquivo isento -> aborta mesmo assim
  python3 -I - "$mf" 2 apps/api/test/env.spec.ts "$(fp x1)" "$(fp SEGREDO)" <<'EOF' || return 1
import json, sys
d = json.load(open(sys.argv[1])); d["secret_scan_exempt"] = [{"file": sys.argv[3], "count": int(sys.argv[2]), "reason": "fixture", "fingerprints": sys.argv[4:]}]
json.dump(d, open(sys.argv[1], "w"), indent=2)
EOF
  printf "const T = 'ghp_%s';\n" "$(printf 'a%.0s' {1..36})" >> "$T/tpl/apps/api/test/env.spec.ts"; tgit -C "$T/tpl" commit -qam forte
  run_j new "$T/o5" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused && assert_nofile "$T/o5"
}
# G31 (N10R2/M, probe do Codex): isenção fixada no conteúdo — senha trocada com a MESMA contagem é recusada;
# pin por sha256 do arquivo; isenção sem pin, com pin desconhecido ou desatualizada é recusada
t_G31_isencao_fixada_no_conteudo() {
  make_template_json "$T/tpl"; mkdir -p "$T/tpl/apps/api/test"
  local spec="$T/tpl/apps/api/test/config.spec.ts" mf="$T/tpl/template.manifest.json"
  printf "export const testUrl = 'postgresql://test:fixture-password-original@127.0.0.1/test';\n" > "$spec"
  tgit -C "$T/tpl" add -A && tgit -C "$T/tpl" commit -q -m fx
  setex() { python3 -I - "$mf" "$1" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["secret_scan_exempt"] = [json.loads(sys.argv[2])]
json.dump(d, open(sys.argv[1], "w"), indent=2)
EOF
  tgit -C "$T/tpl" commit -qam ex; }
  # 1) fingerprints do valor revisado -> aceita
  setex "{\"file\":\"apps/api/test/config.spec.ts\",\"count\":1,\"reason\":\"fixture\",\"fingerprints\":[\"$(fp fixture-password-original)\"]}"
  run_j new "$T/o1" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_rc 0 || return 1
  grep -q "$(fp fixture-password-original)" "$T/o1/.template-manifest.json" || fail_msg "pin não registrado no manifest gerado" || return 1
  # 2) senha trocada, mesma contagem -> recusa (probe do Codex)
  printf "export const testUrl = 'postgresql://test:SYNTHETIC_CHANGED_SENSITIVE_VALUE_234@127.0.0.1/test';\n" > "$spec"; tgit -C "$T/tpl" commit -qam troca
  run_j new "$T/o2" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused && assert_nofile "$T/o2" || return 1
  # 3) pin por sha256 do arquivo (como está no template) -> aceita; arquivo muda, mesma contagem -> recusa
  setex "{\"file\":\"apps/api/test/config.spec.ts\",\"count\":1,\"reason\":\"fixture\",\"sha256\":\"$(sha256sum "$spec" | cut -c1-64)\"}"
  run_j new "$T/o3" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_rc 0 || return 1
  printf "export const testUrl = 'postgresql://test:outra-senha-qualquer@127.0.0.1/test';\n" > "$spec"; tgit -C "$T/tpl" commit -qam troca2
  run_j new "$T/o4" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused && assert_nofile "$T/o4" || return 1
  # 4) isenção sem pin (formato antigo), com os dois pins, chave desconhecida ou fingerprints != count -> manifesto recusado
  local bad
  for bad in '{"file":"apps/api/test/config.spec.ts","count":1,"reason":"fixture"}' \
             "{\"file\":\"apps/api/test/config.spec.ts\",\"count\":1,\"reason\":\"f\",\"sha256\":\"$(sha256sum "$spec" | cut -c1-64)\",\"fingerprints\":[\"$(fp outra-senha-qualquer)\"]}" \
             "{\"file\":\"apps/api/test/config.spec.ts\",\"count\":1,\"reason\":\"f\",\"fingerprints\":[\"$(fp outra-senha-qualquer)\"],\"allow\":true}" \
             "{\"file\":\"apps/api/test/config.spec.ts\",\"count\":2,\"reason\":\"f\",\"fingerprints\":[\"$(fp outra-senha-qualquer)\"]}" \
             '{"file":"apps/api/test/config.spec.ts","count":1,"reason":"f","sha256":"abc"}'; do
    setex "$bad"
    run_j new "$T/o5" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused && assert_nofile "$T/o5" || { fail_msg "aceitou: $bad"; return 1; }
  done
  # 5) isenção desatualizada (arquivo isento sem ocorrência) -> recusa
  setex "{\"file\":\"apps/api/test/config.spec.ts\",\"count\":1,\"reason\":\"f\",\"fingerprints\":[\"$(fp outra-senha-qualquer)\"]}"
  printf "export const ok = 1;\n" > "$spec"; tgit -C "$T/tpl" commit -qam limpo
  run_j new "$T/o6" --template "$T/tpl" --ref "$(tpl_sha "$T/tpl")" --no-add; assert_new_refused && assert_nofile "$T/o6"
}
# R01: real e opcional — JARVIS_REAL_TEMPLATE=<repo do saas-base-template> [JARVIS_REAL_REF=<sha>] [JARVIS_REAL_MANIFEST=<json>]
# gera o projeto, roda npm ci --ignore-scripts, prisma generate e o typecheck da API. Precisa de rede (registry npm).
t_R01_template_real_opcional() {
  [[ -n "${JARVIS_REAL_TEMPLATE:-}" ]] || return 77
  local ref="${JARVIS_REAL_REF:-}" mf="${JARVIS_REAL_MANIFEST:-$ROOT/tests/fixtures/saas-base-template.manifest.json}" t
  [[ -n "$ref" ]] || ref="$(git -C "$JARVIS_REAL_TEMPLATE" rev-parse origin/feat/api-i3)"
  for t in node npm npx; do ln -s "$(real_tool $t)" "$T/bin/$t"; done
  local args=(new "$T/real" --template "$JARVIS_REAL_TEMPLATE" --ref "$ref" --name produto-teste --product-name "Produto Teste")
  git -C "$JARVIS_REAL_TEMPLATE" cat-file -e "$ref:template.manifest.json" 2>/dev/null || args+=(--manifest "$mf")
  run_j "${args[@]}"; cat "$T/out" "$T/err" > "$T/real.gen.log"; assert_rc 0 || return 1
  local o="$T/real" log="${JARVIS_REAL_LOG:-$T/real.log}"
  assert_grep "$o/package.json" '"name": "produto-teste"' || return 1
  if git -C "$o" ls-files | grep -E '(^|/)(\.env|node_modules|dist|\.local)(/|$)'; then fail_msg "arquivo proibido no projeto gerado"; return 1; fi
  { cat "$T/real.gen.log"
    env -i HOME="$T/home" PATH="$T/bin" LANG=C.UTF-8 bash -c 'cd "$1" && set -x && npm ci --ignore-scripts --no-audit --no-fund && (cd apps/api && npx prisma generate) && npm run typecheck -w apps/api' _ "$o"
  } > "$log" 2>&1 || fail_msg "npm ci/prisma generate/typecheck falhou; veja $log: $(tail -15 "$log")"
}

# ---------------------------------------------------------------- N10R: achados da revisão Codex (b16cdab4)
# texto legado V1 (workspace/jarvis em b0033ee) e V0 (install.sh em 94d4fb6), byte a byte
legacy_v1() {  # $1=profile $2=statedir $3=cli
  cat <<EOF
# JARVIS BOOT

Este repositório usa o ENGINEERING OS / JARVIS.

**Perfil de política:** \`$1\`.
**Política (em \`.engineering/jarvis/\`, somente leitura).**
**Estado legado deste tipo de CLI:** \`$2/\`.

Antes de qualquer tarefa:

1. leia \`.engineering/jarvis/JARVIS_CORE.md\` por completo e execute o BOOT;
2. carregue \`.engineering/jarvis/ENGINEERING_OS_INDEX.md\` e selecione módulos por \`.engineering/jarvis/runtime/MODULE_ROUTER.md\`;
3. para T2+, faça o lookup dirigido da Spec e preencha o Policy Coverage antes de mudança material;
4. decida SOLO / ASSISTED / SWARM pela topologia da task e pelas capabilities reais;
5. verifique o resultado real antes de declarar DONE.
@@LOCAL@@
Estado privado novo vive em \`.engineering/state/instances/<id-do-pane-ou-sessao>/\`,
único por processo/conta. O estado antigo em \`$2/\` é histórico;
\`.engineering/jarvis/runtime/\` contém apenas gabaritos compartilhados.
Estado comum de missão/ownership usa o quadro do projeto, se existir.
Reavalie a CAPABILITY_MATRIX no BOOT: o CLI executor aqui é **$3**.

Não duplique a política do ENGINEERING OS neste arquivo. Ele é bootloader.
EOF
}
legacy_v0() {
  cat <<'EOF'
# JARVIS BOOT

Este repositório usa o ENGINEERING OS / JARVIS.

Antes de qualquer tarefa:

1. leia `.engineering/jarvis/JARVIS_CORE.md` por completo e execute o BOOT definido nele;
2. carregue `.engineering/jarvis/ENGINEERING_OS_INDEX.md`;
3. classifique a task T0–T4 e selecione módulos por `.engineering/jarvis/runtime/MODULE_ROUTER.md`;
4. para T2+, faça o lookup dirigido da Spec segundo `.engineering/jarvis/runtime/SPEC_LOOKUP_PROTOCOL.md` e preencha o Policy Coverage antes de mudança material;
5. decida SOLO / ASSISTED / SWARM conforme a topologia da task e as capabilities reais;
6. verifique o resultado real antes de declarar DONE.

Não duplique a política do ENGINEERING OS neste arquivo. Ele é bootloader.
EOF
}
LEGACY_LOCAL='
## DELIVERY_QUALITY
Antes de entregar, leia docs/DELIVERY_QUALITY.md e cumpra o gate visual.

## USER_WORKSTYLE
Leia docs/USER_WORKSTYLE.md: o dono decide escopo; nunca pergunte o que o repositório responde.

## SYSTEM_DESIGN
Leia docs/SYSTEM_DESIGN.md antes de mudar módulos compartilhados.
'
make_legacy_enriched() {  # $1=arquivo
  { printf '# Projeto SaaS\n\nRegra antes do boot: português nas mensagens.\n\n'
    legacy_v1 producao .claude-state claude | L="$LEGACY_LOCAL" awk '$0=="@@LOCAL@@"{print ENVIRON["L"]; next} {print}'
    printf '\n## Regra após o boot\nNunca faça force push em main.\n'
  } > "$1"
}
t_J30_legado_enriquecido_preserva_politica_local() {
  mkdir -p "$T/p"; make_legacy_enriched "$T/p/CLAUDE.md"; cp "$T/p/CLAUDE.md" "$T/before.md"
  run_j add "$T/p"; assert_rc 0 || return 1
  local f="$T/p/CLAUDE.md" l
  while IFS= read -r l; do [[ -z "$l" ]] && continue; assert_grep "$f" "$l" || return 1; done <<< "$LEGACY_LOCAL"
  assert_grep "$f" "Regra antes do boot: português nas mensagens." && assert_grep "$f" "Nunca faça force push em main." || return 1
  [[ "$(count_fixed "$f" "<!-- JARVIS:BEGIN")" -eq 1 && "$(count_fixed "$f" "<!-- JARVIS:END -->")" -eq 1 ]] || fail_msg "bloco gerenciado != 1" || return 1
  assert_nogrep "$f" "por completo e execute o BOOT" && assert_nogrep "$f" "Estado legado deste tipo de CLI" \
    && assert_nogrep "$f" "Ele é bootloader." || return 1
  # ordem preservada: DELIVERY < USER_WORKSTYLE < SYSTEM_DESIGN < regra após; seções locais FORA do bloco gerenciado
  local a b c d e
  a="$(grep -n '^## DELIVERY_QUALITY' "$f" | cut -d: -f1)"; b="$(grep -n '^## USER_WORKSTYLE' "$f" | cut -d: -f1)"
  c="$(grep -n '^## SYSTEM_DESIGN' "$f" | cut -d: -f1)"; d="$(grep -n '^## Regra após o boot' "$f" | cut -d: -f1)"
  e="$(grep -n '^<!-- JARVIS:END -->' "$f" | cut -d: -f1)"
  [[ "$e" -lt "$a" && "$a" -lt "$b" && "$b" -lt "$c" && "$c" -lt "$d" ]] || fail_msg "ordem: END=$e D=$a U=$b S=$c após=$d" || return 1
  # backup do bootloader original antes de reescrever, fora do git
  local bk; bk="$(ls "$T/p/.engineering/backups/"CLAUDE.md.*.bak 2>/dev/null | head -1)"
  [[ -n "$bk" ]] && cmp -s "$bk" "$T/before.md" || fail_msg "backup do bootloader ausente ou diferente" || return 1
  assert_grep "$T/p/.engineering/.gitignore" "/backups/" || return 1
  # idempotente: 2º add não muda nada nem cria outro backup
  local s1 n1; s1="$(sha256sum "$f")"; n1="$(ls "$T/p/.engineering/backups" | wc -l)"
  run_j add "$T/p"; assert_rc 0 || return 1
  [[ "$(sha256sum "$f")" == "$s1" && "$(ls "$T/p/.engineering/backups" | wc -l)" -eq "$n1" ]] || fail_msg "2º add alterou o bootloader ou criou backup"
}
t_J31_legado_editado_ambiguo_recusa_sem_escrever() {
  mkdir -p "$T/p"
  { legacy_v1 producao .claude-state claude | sed 's|^1\. leia `.engineering/jarvis/JARVIS_CORE.md` por completo e execute o BOOT;$|1. leia `.engineering/jarvis/JARVIS_CORE.md` por completo e também docs/REGRAS.md;|' \
      | grep -vx '@@LOCAL@@'; } > "$T/p/CLAUDE.md"
  grep -qF "e também docs/REGRAS.md" "$T/p/CLAUDE.md" || fail_msg "fixture não aplicou a edição" || return 1
  local s0; s0="$(sha256sum "$T/p/CLAUDE.md")"
  run_j add "$T/p"; assert_rc_ne0 || return 1
  [[ "$(sha256sum "$T/p/CLAUDE.md")" == "$s0" ]] || fail_msg "arquivo alterado na recusa" || return 1
  assert_nofile "$T/p/.engineering" && assert_grep "$T/err" "e também docs/REGRAS.md" && assert_grep "$T/err" "diff"
}
t_J32_legado_v0_puro_migra_limpo() {
  mkdir -p "$T/p"; { printf '# App\n\n'; legacy_v0; } > "$T/p/CLAUDE.md"
  run_j add "$T/p"; assert_rc 0 || return 1
  local f="$T/p/CLAUDE.md"
  assert_nogrep "$f" "por completo e execute o BOOT definido nele" && assert_nogrep "$f" "Ele é bootloader." || return 1
  [[ "$(count_fixed "$f" "# JARVIS BOOT")" -eq 1 && "$(count_fixed "$f" "<!-- JARVIS:BEGIN")" -eq 1 ]] || fail_msg "boot duplicado" || return 1
  # nada sobra depois do bloco (legado puro não tem conteúdo local)
  [[ -z "$(sed -n '/^<!-- JARVIS:END -->$/,$p' "$f" | tail -n +2 | tr -d '[:space:]')" ]] || fail_msg "sobra após o bloco: $(sed -n '/JARVIS:END/,$p' "$f")"
}

t_J38_legado_sem_python3_recusa_sem_escrever() {
  rm -f "$T/bin/python3"; mkdir -p "$T/p"; make_legacy_enriched "$T/p/CLAUDE.md"
  local s0; s0="$(sha256sum "$T/p/CLAUDE.md")"
  run_j add "$T/p"; assert_rc_ne0 || return 1
  [[ "$(sha256sum "$T/p/CLAUDE.md")" == "$s0" ]] || fail_msg "arquivo alterado sem python3" || return 1
  assert_nofile "$T/p/.engineering" && assert_grep "$T/err" "python3"
}
# H2: retomada por ownership/estado, nunca por recência
mission() {  # $1=proj $2=instância $3=OWNER $4=STATUS $5=UPDATED_AT
  mkdir -p "$1/.engineering/state/instances/$2"
  printf 'OWNER: %s\nINSTANCE: %s\nSTATUS: %s\nUPDATED_AT: %s\nBRANCH: main\nBASE: abc123\nCLASSE: T2\n\n## PEDIDO DO USUÁRIO (intenção, sem segredos)\n> missão %s\n\n## PRÓXIMO PASSO\nexecutar %s\n' \
    "$3" "$2" "$4" "$5" "$2" "$2" > "$1/.engineering/state/instances/$2/MISSION.md"
}
NOW='2026-12-08T12:00:00Z'
t_S18_template_mission_com_ownership() {
  local m="$T/j/engineering-os/templates/MISSION.md" h
  for h in "OWNER:" "INSTANCE:" "BRANCH:" "BASE:" "UPDATED_AT:" "CLAIMED_BY:" "CLAIMED_AT:" "CLAIM_REASON:" \
           "ACTIVE" "PAUSED" "BLOCKED" "HANDOFF" "CANCELLED" "DONE"; do assert_grep "$m" "$h" || return 1; done
}
t_S19_retomada_sem_recencia() {
  mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  local f k
  for f in "$T/j/engineering-os/JARVIS_BOOT.md" "$T/p/CLAUDE.md" "$T/j/CLAUDE.md"; do
    assert_nogrep "$f" "o mais recente com STATUS diferente de DONE" || return 1
    assert_grep "$f" "nunca por recência" || return 1
  done
  f="$T/j/engineering-os/JARVIS_BOOT.md"
  for k in "OWNER" "HANDOFF" "PAUSED" "CLAIMED_BY" "EVIDÊNCIA, nunca autorização" "mais de uma candidata" ".engineering/state/board/" "BRANCH" "BASE" \
           "EXECUTOR" "provadamente morto" "liveness desconhecida" "UPDATED_AT parado não prova" "--claim" "nunca assuma instância ocupada"; do
    assert_grep "$f" "$k" || return 1; done
  assert_nogrep "$f" "mais de 2 h" || return 1
  for f in "$T/p/CLAUDE.md" "$T/j/CLAUDE.md" "$T/j/engineering-os/templates/MISSION.md" "$T/j/engineering-os/modules/orchestration.md"; do
    assert_grep "$f" "EXECUTOR" || return 1; done
  assert_grep "$T/j/engineering-os/templates/MISSION.md" "identidade estável da missão" || return 1
  # nenhum arquivo da política ainda manda retomar a mais recente
  if grep -rn "mais recente com STATUS" "$T/j/engineering-os" "$T/j/CLAUDE.md" "$T/j/workspace/jarvis"; then fail_msg "regra de recência ainda presente"; return 1; fi
}
# H2-bis: OWNER é a identidade da missão; o EXECUTOR (INSTANCE) tem lease = registro de sessão em state/sessions/
pid_start() { sed 's/^.*) //' "/proc/$1/stat" | awk '{print $20}'; }   # campo 22 de /proc/<pid>/stat
session_rec() {  # $1=proj $2=instância $3=pid $4=start $5=host $6=ended_at(opcional)
  mkdir -p "$1/.engineering/state/sessions"
  printf 'INSTANCE=%s\nCLI=claude\nPID=%s\nPID_START=%s\nHOST=%s\nSTARTED_AT=2026-12-08T09:00:00Z\nENDED_AT=%s\n' "$2" "$3" "$4" "$5" "${6:-}" \
    > "$1/.engineering/state/sessions/$2.env"
}
live_proc() { sleep 300 & LIVE_PID=$!; LIVE_START="$(pid_start "$LIVE_PID")"; }
dead_proc() { sh -c 'exit 0' & DEAD_PID=$!; wait "$DEAD_PID"; }
HOSTN="$(uname -n)"
t_J33_missions_dono_ativo_alheio_nao_e_retomado() {
  mkdir -p "$T/p"; dead_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T09:00:00Z; session_rec "$T/p" claude-a "$DEAD_PID" 1 "$HOSTN"
  mission "$T/p" codex-b 'codex@p' ACTIVE 2026-12-08T11:55:00Z   # B mais recente, de outro dono
  run_j missions "$T/p" --owner 'claude@p' --instance claude-z --now "$NOW"; assert_rc 0 || return 1
  grep -qE '^RESUME claude-a ' "$T/out" || fail_msg "A (executor morto) não é candidata: $(cat "$T/out")" || return 1
  if grep -qE '^(RESUME|CLAIMABLE) codex-b ' "$T/out"; then fail_msg "B (outro dono, liveness desconhecida) virou candidata"; return 1; fi
  grep -qE '^ASK codex-b ' "$T/out" || fail_msg "B não listada para pergunta"
}
t_J34_missions_paused_e_blocked_nao_sao_assumidas() {
  mkdir -p "$T/p"; dead_proc
  mission "$T/p" claude-a 'claude@p' PAUSED 2026-12-08T11:59:00Z; session_rec "$T/p" claude-a "$DEAD_PID" 1 "$HOSTN" 2026-12-08T11:59:30Z
  mission "$T/p" codex-b 'codex@p' BLOCKED 2026-12-08T11:59:00Z
  mission "$T/p" codex-c 'codex@p' CANCELLED 2026-12-08T11:59:00Z
  run_j missions "$T/p" --owner 'claude@p' --instance claude-z --now "$NOW"; [[ "$RC" -eq 1 ]] || fail_msg "esperava exit 1 (nenhuma candidata), veio $RC" || return 1
  if grep -qE '^(RESUME|CLAIMABLE)' "$T/out"; then fail_msg "pausada/bloqueada/cancelada virou candidata: $(cat "$T/out")"; return 1; fi
  grep -qE '^ASK claude-a .*PAUSED' "$T/out" || fail_msg "PAUSED própria deve ser listada para perguntar: $(cat "$T/out")"
}
t_J35_missions_handoff_e_dono_alheio_morto() {
  mkdir -p "$T/p"; dead_proc
  mission "$T/p" claude-h 'claude@p' HANDOFF 2026-12-08T11:59:00Z
  mission "$T/p" codex-h 'codex@p' HANDOFF 2026-12-08T11:59:00Z
  mission "$T/p" codex-old 'codex@p' ACTIVE 2026-12-08T08:00:00Z; session_rec "$T/p" codex-old "$DEAD_PID" 1 "$HOSTN"
  run_j missions "$T/p" --owner 'claude@p' --instance claude-z --now "$NOW"; assert_rc 0 || return 1
  grep -qE '^RESUME claude-h ' "$T/out" || fail_msg "HANDOFF própria não é RESUME: $(cat "$T/out")" || return 1
  grep -qE '^CLAIMABLE codex-h ' "$T/out" || fail_msg "HANDOFF alheia deve exigir claim explícito: $(cat "$T/out")" || return 1
  grep -qE '^CLAIMABLE codex-old ' "$T/out" || fail_msg "ACTIVE alheia com executor morto deve ser CLAIMABLE (só com pedido): $(cat "$T/out")" || return 1
  if grep -qE '^RESUME codex-' "$T/out"; then fail_msg "missão alheia virou RESUME"; fi
}
t_J36_missions_mais_de_uma_candidata_pergunta() {
  mkdir -p "$T/p"; dead_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T10:00:00Z; session_rec "$T/p" claude-a "$DEAD_PID" 1 "$HOSTN"
  mission "$T/p" claude-b 'claude@p' ACTIVE 2026-12-08T11:00:00Z; session_rec "$T/p" claude-b x x "$HOSTN" 2026-12-08T11:05:00Z
  run_j missions "$T/p" --owner 'claude@p' --instance claude-z --now "$NOW"; [[ "$RC" -eq 2 ]] || fail_msg "esperava exit 2 (ambíguo), veio $RC: $(cat "$T/out")" || return 1
  [[ "$(grep -c '^RESUME' "$T/out")" -eq 2 ]] || fail_msg "as duas devem ser listadas"
}
t_J39_mesma_conta_executor_vivo_ask() {
  mkdir -p "$T/p"; live_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T11:59:00Z; session_rec "$T/p" claude-a "$LIVE_PID" "$LIVE_START" "$HOSTN"
  run_j missions "$T/p" --owner 'claude@p' --instance claude-b --now "$NOW"; local rc=$RC; kill "$LIVE_PID" 2>/dev/null
  [[ "$rc" -eq 1 ]] || fail_msg "esperava exit 1 (instância viva), veio $rc: $(cat "$T/out")" || return 1
  grep -qE '^ASK claude-a .*viv' "$T/out" || fail_msg "executor vivo do mesmo OWNER não foi para ASK: $(cat "$T/out")"
}
t_J40_parado_mas_vivo_ask() {
  mkdir -p "$T/p"; live_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T06:00:00Z; session_rec "$T/p" claude-a "$LIVE_PID" "$LIVE_START" "$HOSTN"
  mission "$T/p" codex-a 'codex@p' ACTIVE 2026-12-08T06:00:00Z; session_rec "$T/p" codex-a "$LIVE_PID" "$LIVE_START" "$HOSTN"
  run_j missions "$T/p" --owner 'claude@p' --instance claude-b --now "$NOW"; local rc=$RC; kill "$LIVE_PID" 2>/dev/null
  [[ "$rc" -eq 1 ]] || fail_msg "UPDATED_AT parado não prova morte; esperava exit 1, veio $rc: $(cat "$T/out")" || return 1
  if grep -qE '^(RESUME|CLAIMABLE)' "$T/out"; then fail_msg "executor vivo e parado virou candidato: $(cat "$T/out")"; fi
}
t_J41_executor_morto_resume_sem_pergunta() {
  mkdir -p "$T/p"; dead_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T11:59:00Z; session_rec "$T/p" claude-a "$DEAD_PID" 1 "$HOSTN"
  run_j missions "$T/p" --owner 'claude@p' --instance claude-b --now "$NOW"; assert_rc 0 || return 1
  grep -qE '^RESUME claude-a ' "$T/out" || fail_msg "processo morto não deu RESUME: $(cat "$T/out")" || return 1
  # sessão encerrada pelo hook (SessionEnd) também prova o fim, mesmo com PID desconhecido
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T11:59:00Z; session_rec "$T/p" claude-a "" "" "$HOSTN" 2026-12-08T11:59:30Z
  run_j missions "$T/p" --owner 'claude@p' --instance claude-b --now "$NOW"; assert_rc 0 && grep -qE '^RESUME claude-a ' "$T/out" || fail_msg "sessão encerrada não deu RESUME: $(cat "$T/out")"
}
t_J42_pid_reutilizado_conta_como_morto() {
  mkdir -p "$T/p"; live_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T11:59:00Z; session_rec "$T/p" claude-a "$LIVE_PID" 1 "$HOSTN"   # start-time diferente
  run_j missions "$T/p" --owner 'claude@p' --instance claude-b --now "$NOW"; local rc=$RC; kill "$LIVE_PID" 2>/dev/null
  [[ "$rc" -eq 0 ]] && grep -qE '^RESUME claude-a ' "$T/out" || fail_msg "PID reutilizado tratado como vivo: rc=$rc $(cat "$T/out")"
}
t_J43_liveness_desconhecida_ask() {
  mkdir -p "$T/p"; dead_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T06:00:00Z                       # sem registro de sessão
  mission "$T/p" claude-c 'claude@p' ACTIVE 2026-12-08T06:00:00Z; session_rec "$T/p" claude-c "$DEAD_PID" 1 outro-host   # outro host
  run_j missions "$T/p" --owner 'claude@p' --instance claude-b --now "$NOW"
  [[ "$RC" -eq 1 ]] || fail_msg "liveness desconhecida deve dar exit 1, veio $RC: $(cat "$T/out")" || return 1
  grep -qE '^ASK claude-a .*desconhecid' "$T/out" && grep -qE '^ASK claude-c .*desconhecid' "$T/out" || fail_msg "sem ASK conservador: $(cat "$T/out")"
}
t_J44_claim_atomico_so_um_vence() {
  mkdir -p "$T/p"; dead_proc
  mission "$T/p" claude-a 'claude@p' ACTIVE 2026-12-08T11:00:00Z; session_rec "$T/p" claude-a "$DEAD_PID" 1 "$HOSTN"
  local i pids=()
  for i in b c d e; do
    ( env -i HOME="$T/home" JARVIS_WORKSPACE="$T/ws" PATH="$T/bin" LANG=C.UTF-8 bash "$T/j/workspace/jarvis" missions "$T/p" \
        --owner 'claude@p' --instance "claude-$i" --claim claude-a --reason "teste de corrida" >"$T/claim.$i.out" 2>&1; echo $? > "$T/claim.$i.rc" ) &
    pids+=($!)
  done
  wait "${pids[@]}"
  local wins=0 winner=""
  for i in b c d e; do [[ "$(cat "$T/claim.$i.rc")" == 0 ]] && { wins=$((wins+1)); winner="claude-$i"; }; done
  [[ "$wins" -eq 1 ]] || fail_msg "esperava 1 vencedor, houve $wins: $(head -n2 "$T"/claim.*.out)" || return 1
  local m="$T/p/.engineering/state/instances/claude-a/MISSION.md"
  grep -qx "INSTANCE: $winner" "$m" && grep -qx "CLAIMED_BY: $winner" "$m" && grep -q '^CLAIMED_AT: 20' "$m" \
    && grep -qx 'CLAIM_REASON: teste de corrida' "$m" || fail_msg "MISSION não registrou o claim de $winner: $(head -12 "$m")"
}
t_J45_hook_de_sessao_registra_e_encerra() {
  mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1; live_proc
  printf '{"session_id":"abcdef1234567890","cwd":"%s","hook_event_name":"SessionStart"}' "$T/p" > "$T/hook.json"
  env -i HOME="$T/home" JARVIS_WORKSPACE="$T/ws" PATH="$T/bin" LANG=C.UTF-8 bash "$T/j/workspace/jarvis" session start --cli claude --pid "$LIVE_PID" \
    < "$T/hook.json" > "$T/out" 2>"$T/err"; local rc=$?
  [[ "$rc" -eq 0 ]] || { kill "$LIVE_PID"; fail_msg "session start rc=$rc: $(cat "$T/err")"; return 1; }
  local r="$T/p/.engineering/state/sessions/claude-abcdef12.env"
  grep -qx "PID=$LIVE_PID" "$r" && grep -qx "PID_START=$LIVE_START" "$r" && grep -qx "HOST=$HOSTN" "$r" || { kill "$LIVE_PID"; fail_msg "registro: $(cat "$r" 2>&1)"; return 1; }
  grep -q 'INSTANCE=claude-abcdef12' "$T/out" && grep -q 'OWNER=claude@p' "$T/out" || { kill "$LIVE_PID"; fail_msg "contexto sem INSTANCE/OWNER: $(cat "$T/out")"; return 1; }
  # outra sessão vê a missão do executor vivo como ASK
  mission "$T/p" claude-abcdef12 'claude@p' ACTIVE 2026-12-08T11:59:00Z
  printf '{"session_id":"99999999aaaa","cwd":"%s","hook_event_name":"SessionStart"}' "$T/p" | env -i HOME="$T/home" JARVIS_WORKSPACE="$T/ws" PATH="$T/bin" LANG=C.UTF-8 \
    bash "$T/j/workspace/jarvis" session start --cli claude --pid "$$" > "$T/out2" 2>&1
  grep -qE 'ASK claude-abcdef12 ' "$T/out2" || { kill "$LIVE_PID"; fail_msg "2ª sessão não recebeu ASK: $(cat "$T/out2")"; return 1; }
  # SessionEnd encerra o lease; a missão passa a RESUME para o mesmo OWNER
  printf '{"session_id":"abcdef1234567890","cwd":"%s","hook_event_name":"SessionEnd"}' "$T/p" | env -i HOME="$T/home" JARVIS_WORKSPACE="$T/ws" PATH="$T/bin" LANG=C.UTF-8 \
    bash "$T/j/workspace/jarvis" session end > /dev/null 2>&1
  kill "$LIVE_PID" 2>/dev/null
  grep -q '^ENDED_AT=20' "$r" || fail_msg "SessionEnd não encerrou: $(cat "$r")" || return 1
  run_j missions "$T/p" --owner 'claude@p' --instance claude-99999999 --now "$NOW"; assert_rc 0 && grep -qE '^RESUME claude-abcdef12 ' "$T/out" || fail_msg "após SessionEnd: $(cat "$T/out")"
}
t_J46_add_instala_hooks_locais() {
  mkdir -p "$T/p/.claude"; printf '{\n  "permissions": {"allow": ["Bash(npm test:*)"]}\n}\n' > "$T/p/.claude/settings.local.json"
  run_j add "$T/p"; assert_rc 0 || return 1
  local s="$T/p/.claude/settings.local.json"
  python3 -I - "$s" <<'EOF' || { fail_msg "settings.local.json: $(cat "$s")"; return 1; }
import json, sys
d = json.load(open(sys.argv[1]))
assert d["permissions"]["allow"] == ["Bash(npm test:*)"], "chave do usuário perdida"
for ev, arg in (("SessionStart", "start"), ("SessionEnd", "end")):
    cmds = [h["command"] for m in d["hooks"][ev] for h in m["hooks"]]
    assert sum("jarvis-session" in c and arg in c for c in cmds) == 1, (ev, cmds)
EOF
  [[ -x "$T/p/.engineering/hooks/jarvis-session" ]] || fail_msg "hook ausente" || return 1
  assert_grep "$T/p/.engineering/.gitignore" "/hooks/" || return 1
  local h1; h1="$(sha256sum "$s")"; run_j add "$T/p"; assert_rc 0 || return 1
  [[ "$(sha256sum "$s")" == "$h1" ]] || fail_msg "2º add alterou settings.local.json" || return 1
  # JSON inválido do usuário: não sobrescreve, avisa e segue (liveness fica desconhecida -> ASK)
  mkdir -p "$T/q/.claude"; printf '{ invalido' > "$T/q/.claude/settings.local.json"
  run_j add "$T/q"; assert_rc 0 || return 1
  [[ "$(cat "$T/q/.claude/settings.local.json")" == "{ invalido" ]] || fail_msg "JSON inválido foi sobrescrito" || return 1
  assert_grep "$T/err" "settings.local.json"
}

# M1: MISSION.md nunca guarda segredo; state/ é git-ignorado
t_S20_mission_lint_acusa_segredo() {
  local m="$T/MISSION.md" tok="ghp_$(printf 'Z%.0s' {1..36})" sec
  for sec in "Use o token $tok para publicar" "DATABASE_URL=postgres://app:Senh4Real9x@db.prod:5432/app" \
             "API_KEY=9f8e7d6c5b4a39281706f5e4" "-----BEGIN OPENSSH PRIVATE KEY-----" "conecte em redis://:hunter2hunter2@cache:6379"; do
    printf 'OWNER: claude@p\nSTATUS: ACTIVE\n\n## PEDIDO DO USUÁRIO (intenção, sem segredos)\n> %s\n' "$sec" > "$m"
    python3 -I "$ROOT/tests/check_policy.py" mission-lint "$m" >"$T/out" 2>&1 && { fail_msg "lint não acusou: ${sec:0:30}"; return 1; }
    if grep -qE 'Senh4Real9x|hunter2hunter2|9f8e7d6c5b4a|ZZZZZZZZZZ' "$T/out"; then fail_msg "lint imprimiu o segredo"; return 1; fi
  done
  printf 'OWNER: claude@p\nSTATUS: ACTIVE\n\n## PEDIDO DO USUÁRIO (intenção, sem segredos)\n> publicar com o token [REDACTED:github-token]; banco em ${DATABASE_URL}\nDATABASE_URL=postgres://app:CHANGE_ME@127.0.0.1/app\n' > "$m"
  python3 -I "$ROOT/tests/check_policy.py" mission-lint "$m" >"$T/out" 2>&1 || fail_msg "sanitizado reprovado: $(cat "$T/out")"
}
t_S21_regra_de_redaction_antes_da_primeira_escrita() {
  mkdir -p "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  local b="$T/j/engineering-os/JARVIS_BOOT.md" t="$T/j/engineering-os/templates/MISSION.md" f
  assert_grep "$b" "§346" && assert_grep "$b" "[REDACTED:" && assert_grep "$b" "nunca copie valores de .env" || return 1
  assert_grep "$t" "PEDIDO DO USUÁRIO (intenção, sem segredos)" && assert_grep "$t" "[REDACTED:" && assert_nogrep "$t" "exatamente como veio" || return 1
  for f in "$b" "$t" "$T/p/CLAUDE.md" "$T/j/CLAUDE.md"; do assert_nogrep "$f" "pedido do usuário literal" || return 1; done
  for f in "$T/p/CLAUDE.md" "$T/j/CLAUDE.md"; do assert_grep "$f" "sem segredos" || return 1; done
  # a regra vem antes da primeira escrita no bootloader gerado
  local lr lw
  lr="$(grep -n 'sem segredos' "$T/p/CLAUDE.md" | head -1 | cut -d: -f1)"; lw="$(grep -n 'PRIMEIRA ação' "$T/p/CLAUDE.md" | head -1 | cut -d: -f1)"
  [[ -n "$lr" && "$lr" -le "$lw" ]] || fail_msg "redaction ($lr) não está na regra de primeira escrita ($lw)"
}
t_J37_state_git_ignorado_no_projeto() {
  mkdir -p "$T/p"; tgit init -q "$T/p"; run_j add "$T/p"; assert_rc 0 || return 1
  mkdir -p "$T/p/.engineering/state/instances/x"; printf 'x\n' > "$T/p/.engineering/state/instances/x/MISSION.md"
  tgit -C "$T/p" check-ignore -q .engineering/state/instances/x/MISSION.md || fail_msg "MISSION.md não é git-ignorado" || return 1
  tgit -C "$T/p" add -A; if tgit -C "$T/p" diff --cached --name-only | grep -q 'state/'; then fail_msg "state/ entrou no índice"; fi
}

# OBS: o boot exige o conjunto mínimo {81, 80, 159, 77, 139}; MUTAÇÃO: remover qualquer um reprova
t_S22_boot_mutacao_secoes_minimas() {
  local n
  for n in 80 81 159 77 139; do
    rm -rf "$T/mut"; cp -a "$T/j/engineering-os" "$T/mut"
    # remove a seção inteira do BOOT, mantendo o ponteiro §N no mapa
    N="$n" awk 'BEGIN{n=ENVIRON["N"]} $0 ~ "^# "n"\\. "{skip=1; next} skip && /^# /{skip=0} !skip{print}' "$T/j/engineering-os/JARVIS_BOOT.md" > "$T/mut/JARVIS_BOOT.md"
    grep -q "^# $n\. " "$T/mut/JARVIS_BOOT.md" && { fail_msg "mutação de §$n não aplicada"; return 1; }
    grep -q "§$n" "$T/mut/JARVIS_BOOT.md" || { fail_msg "ponteiro §$n sumiu (mutação errada)"; return 1; }
    if python3 -I "$ROOT/tests/check_policy.py" boot "$T/mut" >"$T/out" 2>&1; then fail_msg "check boot passou sem §$n: $(tail -2 "$T/out")"; return 1; fi
  done
  python3 -I "$ROOT/tests/check_policy.py" boot "$T/j/engineering-os" >"$T/out" 2>&1 || fail_msg "original reprovado: $(cat "$T/out")"
}

# ---------------------------------------------------------------- runner
main() {
  local filters=("$@") fns fn id ok n=0 r
  SBLIST="$(mktemp "${TMPDIR:-/tmp}/jarvis-test-list.XXXXXX")"
  mapfile -t fns < <(declare -F | awk '{print $3}' | grep -E '^t_[A-Z][0-9]+_' | sort)
  echo "# Jarvis tests — árvore: $SRC"
  for fn in "${fns[@]}"; do
    id="${fn#t_}"; id="${id%%_*}"
    if [[ ${#filters[@]} -gt 0 ]]; then ok=0; for f in "${filters[@]}"; do [[ "$id" == "$f"* ]] && ok=1; done; [[ $ok -eq 1 ]] || continue; fi
    n=$((n+1)); new_sandbox
    ( set +e; "$fn" ); r=$?
    if [[ $r -eq 0 ]]; then PASS=$((PASS+1)); echo "ok $n - ${fn#t_}"
    elif [[ $r -eq 77 ]]; then SKIP=$((SKIP+1)); SKIPPED+=("$id"); echo "ok $n - ${fn#t_} # SKIP"
    else FAIL=$((FAIL+1)); FAILED+=("$id"); echo "not ok $n - ${fn#t_}"; [[ -f "$T/.fail" ]] && cat "$T/.fail"; fi
    [[ -f "$T/.note" ]] && cat "$T/.note"
    cleanup_sandbox
    local sb; while IFS= read -r sb; do T="$sb"; cleanup_sandbox; done < "$SBLIST"; : > "$SBLIST"
  done
  rm -f "$SBLIST"
  echo "1..$n"
  echo "# PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
  [[ $FAIL -eq 0 ]] || echo "# FAILED: ${FAILED[*]}"
  [[ $FAIL -eq 0 ]]
}
main "$@"
