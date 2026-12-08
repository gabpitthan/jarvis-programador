#!/usr/bin/env python3
"""Verificações estáticas da política do ENGINEERING OS.

    check_policy.py index  <engineering-os-dir>   Index aponta para os cabeçalhos certos da Spec
    check_policy.py parity <engineering-os-dir>   cada seção `# N.` do Core é cópia fiel da Spec
    check_policy.py fix-index <engineering-os-dir> reescreve as faixas de linha do Index a partir da Spec
    check_policy.py boot   <engineering-os-dir>   JARVIS_BOOT.md traz a §81 integral (cópia fiel da Spec),
                                                  só seções fiéis à Spec, e um ponteiro §N para cada seção do Core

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
    if 81 not in boot:
        errors.append("§81 POLICY HIERARCHY ausente do boot")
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


def main(argv):
    if len(argv) != 3 or argv[1] not in ("index", "parity", "fix-index", "boot"):
        print(__doc__)
        return 2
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
