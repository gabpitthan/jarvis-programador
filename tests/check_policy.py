#!/usr/bin/env python3
"""Verificações estáticas da política do ENGINEERING OS.

    check_policy.py index  <engineering-os-dir>   Index aponta para os cabeçalhos certos da Spec
    check_policy.py parity <engineering-os-dir>   cada seção `# N.` do Core é cópia fiel da Spec
    check_policy.py fix-index <engineering-os-dir> reescreve as faixas de linha do Index a partir da Spec
    check_policy.py boot   <engineering-os-dir>   JARVIS_BOOT.md traz §81/80/159/77/139 integrais (cópia fiel da Spec),
                                                  só seções fiéis à Spec, e um ponteiro §N para cada seção do Core
    check_policy.py mission-lint <MISSION.md>     acusa segredo persistido (mesmos padrões do jarvis new); não imprime valores

Saída 0 = PASS; 1 = FAIL (com a lista de divergências).
"""
import re
import sys
from pathlib import Path

HEAD = re.compile(r"^# (\d+)\. (.*)$")
ROW = re.compile(r"^\|\s*(\d+)\s*\|\s*(\d+)-(\d+)\s*\|\s*(.*?)\s*\|\s*(.*?)\s*\|\s*$")


def spec_sections(lines):
    """{numero: (linha_inicio, linha_fim, titulo)} — fim = linha antes do próximo `# N.`."""
    heads = [(i, int(m.group(1)), m.group(2).strip())
             for i, l in enumerate(lines, 1) if (m := HEAD.match(l))]
    out = {}
    for k, (i, n, title) in enumerate(heads):
        end = heads[k + 1][0] - 1 if k + 1 < len(heads) else len(lines)
        if n in out:
            raise SystemExit(f"FAIL: seção {n} duplicada na Spec (linhas {out[n][0]} e {i})")
        out[n] = (i, end, title)
    return out


def body_by_section(lines):
    out, cur = {}, None
    for l in lines:
        m = HEAD.match(l)
        if m:
            cur = int(m.group(1))
            out[cur] = []
        elif l.startswith("# "):
            cur = None
        if cur is not None:
            out[cur].append(l.rstrip())
    return out


def norm(body):
    return [x for x in body if x.strip() and x.strip() != "---"]


def cmd_index(eos, fix=False):
    spec = (eos / "ENGINEERING_OS_SPEC.md").read_text(encoding="utf-8").splitlines()
    secs = spec_sections(spec)
    idx_path = eos / "ENGINEERING_OS_INDEX.md"
    idx = idx_path.read_text(encoding="utf-8").split("\n")
    errors, seen, new = [], set(), []
    for l in idx:
        m = ROW.match(l)
        if not m:
            new.append(l)
            continue
        n, a, b, title, tags = int(m.group(1)), int(m.group(2)), int(m.group(3)), m.group(4), m.group(5)
        seen.add(n)
        s = secs.get(n)
        if not s:
            errors.append(f"seção {n} do Index não existe na Spec")
            new.append(l)
            continue
        if s[2] != title:
            errors.append(f"seção {n}: título Index '{title}' != Spec '{s[2]}'")
        if (a, b) != (s[0], s[1]):
            errors.append(f"seção {n}: Index {a}-{b} != Spec {s[0]}-{s[1]}")
        new.append(f"| {n} | {s[0]}-{s[1]} | {s[2]} | {tags} |")
    missing = sorted(set(secs) - seen)
    if missing:
        errors.append(f"seções da Spec ausentes do Index: {missing}")
    if fix:
        idx_path.write_text("\n".join(new), encoding="utf-8")
        print(f"Index reescrito ({len(seen)} linhas)")
        return 0
    for e in errors:
        print("FAIL:", e)
    print(f"index: {len(seen)} entradas, {len(errors)} divergências")
    return 1 if errors else 0


def cmd_parity(eos):
    core = body_by_section((eos / "JARVIS_CORE.md").read_text(encoding="utf-8").split("\n"))
    spec = body_by_section((eos / "ENGINEERING_OS_SPEC.md").read_text(encoding="utf-8").split("\n"))
    bad = 0
    for n in sorted(core):
        a, b = norm(core[n]), norm(spec.get(n, []))
        if a != b:
            bad += 1
            only_core = [x for x in a if x not in b][:4]
            only_spec = [x for x in b if x not in a][:4]
            print(f"FAIL: seção {n} do Core diverge da Spec")
            for x in only_core:
                print("   +core:", x[:110])
            for x in only_spec:
                print("   +spec:", x[:110])
    print(f"parity: {len(core)} seções do Core, {bad} divergentes")
    return 1 if bad else 0


REQUIRED_BOOT = (81, 80, 159, 77, 139)


def cmd_boot(eos):
    bp = eos / "JARVIS_BOOT.md"
    if not bp.is_file():
        print("FAIL: JARVIS_BOOT.md ausente")
        return 1
    text = bp.read_text(encoding="utf-8")
    boot = body_by_section(text.split("\n"))
    spec = body_by_section((eos / "ENGINEERING_OS_SPEC.md").read_text(encoding="utf-8").split("\n"))
    core = body_by_section((eos / "JARVIS_CORE.md").read_text(encoding="utf-8").split("\n"))
    errors = []
    # conjunto mínimo SEMPRE carregado: precedência, autonomia, permissões, investigar antes de perguntar, retomada
    for n in REQUIRED_BOOT:
        if n not in boot:
            errors.append(f"§{n} ausente do boot (conjunto mínimo {sorted(REQUIRED_BOOT)})")
    for n in sorted(boot):
        if norm(boot[n]) != norm(spec.get(n, [])):
            errors.append(f"seção {n} do boot diverge da Spec")
    missing = [n for n in sorted(core) if not re.search(rf"§{n}\b", text)]
    if missing:
        errors.append(f"seções do Core sem ponteiro §N no boot: {missing}")
    for e in errors:
        print("FAIL:", e)
    print(f"boot: {len(boot)} seções integrais, {len(core)} seções do Core, {len(errors)} falhas")
    return 1 if errors else 0


SECRET_STRONG = re.compile(r"-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,}"
                           r"|xox[baprs]-[A-Za-z0-9-]{10,}|[sr]k_(live|test)_[A-Za-z0-9]{16,}|AIza[0-9A-Za-z_-]{35}")
URL_CRED = re.compile(r"[a-z][a-z0-9+.-]*://[^/:@\s]*:([^@/\s]+)@")
# em MISSION.md o pedido vem citado/listado: aceita prefixo markdown (>, -, *, `) e atribuição no meio da frase
KEY_ASSIGN = re.compile(r"(?:^|[\s>`'\"(*-])(export\s+)?[A-Z0-9_]*(SECRET|PASSWORD|PASSWD|PRIVATE_KEY|VAPID_PRIVATE|API_KEY|TOKEN)[A-Z0-9_]*\s*=(\S*)")
PLACEHOLDER = re.compile(r"^(|\$\{?[A-Za-z_][A-Za-z0-9_]*\}?|<[^<>]*>|\[REDACTED(:[^\]]*)?\]|change[_-]?me|password|senha|secret|example|placeholder"
                         r"|x{3,}|\*{3,}|your[_-][a-z0-9_-]*|replace[_-][a-z0-9_-]*)$", re.I)


def is_ph(v):
    v = v.strip().strip("\"'")
    return bool(PLACEHOLDER.match(v)) or (v.startswith("${") and v.endswith("}"))


def cmd_mission_lint(path):
    bad = []
    for n, l in enumerate(Path(path).read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        m = SECRET_STRONG.search(l)
        if m:
            bad.append((n, "token/chave privada"))
            continue
        if any(not is_ph(u.group(1)) for u in URL_CRED.finditer(l)):
            bad.append((n, "URL com senha"))
            continue
        for k in KEY_ASSIGN.finditer(l):
            v = k.group(3).split("#")[0].strip().rstrip(".,;)`")
            if len(v.strip("\"'")) >= 8 and not is_ph(v):
                bad.append((n, "CHAVE=valor sensível"))
                break
    for n, kind in bad:
        print(f"FAIL: {path}:{n}: {kind} (valor não impresso; troque por [REDACTED:<tipo>] ou ${{VAR}}; §346)")
    print(f"mission-lint: {len(bad)} achado(s)")
    return 1 if bad else 0


def main(argv):
    if len(argv) != 3 or argv[1] not in ("index", "parity", "fix-index", "boot", "mission-lint"):
        print(__doc__)
        return 2
    if argv[1] == "mission-lint":
        return cmd_mission_lint(argv[2])
    eos = Path(argv[2])
    if argv[1] == "index":
        return cmd_index(eos)
    if argv[1] == "fix-index":
        return cmd_index(eos, fix=True)
    if argv[1] == "boot":
        return cmd_boot(eos)
    return cmd_parity(eos)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
