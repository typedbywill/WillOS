#!/usr/bin/env python3
"""willosctl: backend do WillOS Center.

Toda saída é JSON (um objeto por linha nos comandos de streaming), para que a
interface QML nunca precise tocar arquivos nem interpretar texto livre.

As preferências editáveis vivem em `<repo>/willos-center.json`, arquivo local
ignorado pelo Git e lido por modules/willos-center.nix. As mudanças ainda não
aplicadas ficam em `~/.local/state/willos/pending.json`, que guarda o
documento completo desejado; a fila é a diferença entre ele e o arquivo atual.
"""

import argparse
import copy
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "willos"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", HOME / ".cache")) / "willos"
PENDING_FILE = STATE_DIR / "pending.json"
EFFECTIVE_CACHE = CACHE_DIR / "effective.json"
PROFILES = Path("/nix/var/nix/profiles")
ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07|\r")

# Campos editáveis: chave -> (tipo, valores aceitos ou None, rótulo)
FIELDS = {
    "local.fullName": ("str", None, "Nome completo"),
    "local.gitName": ("str", None, "Autor Git"),
    "local.gitEmail": ("str", None, "E-mail Git"),
    "local.timeZone": ("str", None, "Fuso horário"),
    "local.locale": ("str", None, "Locale"),
    "local.xkbLayout": ("str", None, "Layout de teclado"),
    "local.consoleKeyMap": ("str", None, "Teclado do console"),
    "gpu.type": ("enum", ["intel", "nvidia", "hybrid-intel-nvidia", "amd", "none"], "GPU"),
    "autoSync.enable": ("bool", None, "Auto-sync"),
    "autoSync.interval": ("str", None, "Intervalo do auto-sync"),
    "autoSync.randomizedDelay": ("str", None, "Atraso aleatório do auto-sync"),
    "autoSync.branch": ("str", None, "Branch do auto-sync"),
    "autoSync.action": ("enum", ["switch", "boot"], "Ação do auto-sync"),
    "sunshine.enable": ("bool", None, "Sunshine"),
}
PACKAGE_SCOPES = ("system", "user")
ATTR_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_'+-]*(\.[A-Za-z_][A-Za-z0-9_'+-]*)*$")

EFFECTIVE_EXPR = """c: {
  hostName = c.networking.hostName;
  local = { inherit (c.willos.local) username fullName gitName gitEmail timeZone locale xkbLayout consoleKeyMap; };
  gpu = { type = c.myHardware.gpu.type; };
  autoSync = { inherit (c.willos.autoSync) enable interval randomizedDelay branch action; };
  sunshine = { enable = c.willos.sunshine.enable; };
}"""


class Fail(Exception):
    pass


CHILD = None  # processo em execução no streaming, para repassar o cancelamento
CANCELLED = False


def on_terminate(_signum, _frame):
    """SIGTERM/SIGINT vindos da GUI: encerra o grupo do filho e deixa o
    fluxo normal (restauração do backup, evento de resultado) terminar."""
    global CANCELLED
    if CHILD is not None and CHILD.poll() is None:
        CANCELLED = True
        try:
            os.killpg(CHILD.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    else:
        sys.exit(130)


# ---------------------------------------------------------------- utilidades

def out(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def repo_dir():
    candidates = [os.environ.get("WILLOS_REPO"), HOME / "willos", HOME / "WillOS"]
    for c in candidates:
        if c and (Path(c) / "flake.nix").is_file():
            return Path(c)
    raise Fail("Repositório WillOS não encontrado (defina WILLOS_REPO).")


def center_file():
    return repo_dir() / "willos-center.json"


def read_json(path, default):
    try:
        return json.loads(Path(path).read_text())
    except FileNotFoundError:
        return copy.deepcopy(default)
    except json.JSONDecodeError as e:
        raise Fail(f"{path} não é um JSON válido: {e}")


def write_json(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
    os.replace(tmp, path)


def run(cmd, cwd=None, env=None, check=True):
    p = subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True)
    if check and p.returncode != 0:
        raise Fail((p.stderr or p.stdout).strip().splitlines()[-1] if (p.stderr or p.stdout).strip() else f"{cmd[0]} falhou")
    return p


def get_path(doc, key):
    cur = doc
    for part in key.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return None
        cur = cur[part]
    return cur


def set_path(doc, key, value):
    parts = key.split(".")
    cur = doc
    for part in parts[:-1]:
        cur = cur.setdefault(part, {})
    if value is None:
        cur.pop(parts[-1], None)
        # remove seções vazias
        if not cur and len(parts) > 1:
            parent = get_path(doc, ".".join(parts[:-2])) if len(parts) > 2 else doc
            parent.pop(parts[-2], None)
    else:
        cur[parts[-1]] = value


def parse_value(key, raw):
    if key not in FIELDS:
        raise Fail(f"Campo desconhecido: {key}")
    kind, allowed, _ = FIELDS[key]
    if raw is None:
        return None
    if kind == "bool":
        if raw.lower() in ("true", "1", "sim", "on"):
            return True
        if raw.lower() in ("false", "0", "nao", "não", "off"):
            return False
        raise Fail(f"{key} espera true/false")
    if kind == "enum" and raw not in allowed:
        raise Fail(f"{key} aceita: {', '.join(allowed)}")
    if key == "local.timeZone" and not Path("/etc/zoneinfo", raw).is_file():
        raise Fail(f"Fuso horário desconhecido: {raw}")
    if key == "local.gitEmail" and raw and "@" not in raw:
        raise Fail("E-mail Git inválido")
    return raw


# ---------------------------------------------------------------- fila

def load_center():
    return read_json(center_file(), {})


def load_desired():
    return read_json(PENDING_FILE, load_center())


def save_desired(desired):
    if desired == load_center():
        PENDING_FILE.unlink(missing_ok=True)
    else:
        write_json(PENDING_FILE, desired)


def diff_docs(current, desired):
    changes = []
    for key, (_, _, label) in FIELDS.items():
        a, b = get_path(current, key), get_path(desired, key)
        if a != b:
            changes.append({"key": key, "label": label, "old": a, "new": b})
    for scope in PACKAGE_SCOPES:
        a = set(get_path(current, f"packages.{scope}") or [])
        b = set(get_path(desired, f"packages.{scope}") or [])
        for name in sorted(b - a):
            changes.append({"key": f"packages.{scope}", "label": f"Instalar {name}", "op": "add", "package": name, "scope": scope})
        for name in sorted(a - b):
            changes.append({"key": f"packages.{scope}", "label": f"Remover {name}", "op": "remove", "package": name, "scope": scope})
    return changes


def cmd_pending(args):
    if args.action == "list" or args.action == "diff":
        out({"changes": diff_docs(load_center(), load_desired())})
    elif args.action == "discard":
        PENDING_FILE.unlink(missing_ok=True)
        out({"ok": True, "changes": []})
    elif args.action == "set":
        if not args.key:
            raise Fail("Uso: pending set <campo> [valor]  (sem valor = voltar ao padrão do local-config.nix)")
        desired = load_desired()
        set_path(desired, args.key, parse_value(args.key, args.value))
        save_desired(desired)
        out({"ok": True, "changes": diff_docs(load_center(), desired)})


# ---------------------------------------------------------------- pacotes

def cmd_pkg(args):
    if args.action == "search":
        return pkg_search(" ".join(args.names))
    if args.action == "list":
        desired, center = load_desired(), load_center()
        out({scope: [{"name": n, "pending": n not in (get_path(center, f"packages.{scope}") or [])}
                     for n in (get_path(desired, f"packages.{scope}") or [])]
             for scope in PACKAGE_SCOPES})
        return
    if not args.names:
        raise Fail("Informe ao menos um pacote")
    desired = load_desired()
    key = f"packages.{args.scope}"
    names = list(get_path(desired, key) or [])
    for name in args.names:
        if not ATTR_RE.match(name):
            raise Fail(f"Nome de pacote inválido: {name}")
        if args.action == "add":
            if not args.no_check:
                check_package_exists(name)
            if name not in names:
                names.append(name)
        elif name in names:
            names.remove(name)
    set_path(desired, key, sorted(names) or None)
    if not get_path(desired, "packages"):
        desired.pop("packages", None)
    save_desired(desired)
    out({"ok": True, "changes": diff_docs(load_center(), desired)})


def check_package_exists(name):
    p = run(["nix", "eval", "--inputs-from", str(repo_dir()), "--raw",
             f"nixpkgs#{name}.name"], check=False)
    if p.returncode != 0:
        raise Fail(f"O pacote '{name}' não existe no nixpkgs fixado pelo flake.")


def pkg_search(query):
    query = query.strip()
    if len(query) < 2:
        out({"query": query, "results": []})
        return
    cache = CACHE_DIR / "search"
    cache.mkdir(parents=True, exist_ok=True)
    lock_mtime = int((repo_dir() / "flake.lock").stat().st_mtime)
    cached = cache / f"{re.sub(r'[^a-z0-9]+', '_', query.lower())}-{lock_mtime}.json"
    if cached.is_file():
        out(json.loads(cached.read_text()))
        return
    p = run(["nix", "search", "--json", "--inputs-from", str(repo_dir()), "nixpkgs", query])
    raw = json.loads(p.stdout or "{}")
    results = []
    q = query.lower()
    for key, info in raw.items():
        attr = key.split(".", 2)[2] if key.startswith("legacyPackages.") else key
        pname = info.get("pname", attr)
        score = (0 if attr.lower() == q or pname.lower() == q
                 else 1 if attr.lower().startswith(q) else 2 if q in attr.lower() else 3)
        results.append({"attr": attr, "pname": pname, "version": info.get("version", ""),
                        "description": info.get("description", ""), "_s": (score, len(attr), attr)})
    results.sort(key=lambda r: r["_s"])
    for r in results:
        del r["_s"]
    payload = {"query": query, "total": len(results), "results": results[:60]}
    cached.write_text(json.dumps(payload, ensure_ascii=False))
    out(payload)


# ---------------------------------------------------------------- estado

def effective(refresh=False):
    """Valores efetivos avaliados no flake (lento: usa cache)."""
    repo = repo_dir()
    stamp = []
    for name in ("local-config.nix", "willos-center.json", "flake.lock", "flake.nix"):
        f = repo / name
        stamp.append(f.stat().st_mtime if f.exists() else 0)
    cache = read_json(EFFECTIVE_CACHE, {})
    if not refresh and cache.get("stamp") == stamp:
        return cache["value"], False
    env = dict(os.environ, FLAKE_DIR=str(repo))
    p = run(["nix", "eval", "--impure", "--json",
             f"{repo}#nixosConfigurations.willos.config", "--apply", EFFECTIVE_EXPR],
            cwd=repo, env=env)
    value = json.loads(p.stdout)
    write_json(EFFECTIVE_CACHE, {"stamp": stamp, "value": value})
    return value, True


def cmd_state(args):
    try:
        eff, fresh = effective(refresh=args.refresh)
        err = None
    except Fail as e:
        cache = read_json(EFFECTIVE_CACHE, {})
        eff, fresh, err = cache.get("value", {}), False, str(e)
    desired, center = load_desired(), load_center()
    fields = []
    for key, (kind, allowed, label) in FIELDS.items():
        fields.append({
            "key": key, "label": label, "kind": kind, "options": allowed,
            "effective": get_path(eff, key),
            "override": get_path(center, key),
            "desired": get_path(desired, key),
        })
    out({"hostName": eff.get("hostName"), "username": get_path(eff, "local.username"),
         "fields": fields, "changes": diff_docs(center, desired),
         "fresh": fresh, "evalError": err})


def git(*a):
    p = run(["git", "-C", str(repo_dir()), *a], check=False)
    return p.stdout.strip() if p.returncode == 0 else ""


def systemd_show(unit, *props, user=False):
    cmd = ["systemctl"] + (["--user"] if user else []) + ["show", unit] + [f"-p{p}" for p in props]
    p = run(cmd, check=False)
    return dict(line.split("=", 1) for line in p.stdout.splitlines() if "=" in line)


def current_generation():
    link = os.readlink(PROFILES / "system")
    m = re.search(r"system-(\d+)-link", link)
    return int(m.group(1)) if m else None


def cmd_status(_args):
    repo = repo_dir()
    ahead_behind = git("rev-list", "--left-right", "--count", "@{upstream}...HEAD").split()
    lock = read_json(repo / "flake.lock", {})
    now = time.time()
    inputs = []
    for name in lock.get("nodes", {}).get("root", {}).get("inputs", {}):
        locked = lock["nodes"].get(name, {}).get("locked", {})
        if "lastModified" in locked:
            inputs.append({"name": name, "rev": locked.get("rev", "")[:7],
                           "ageDays": int((now - locked["lastModified"]) / 86400)})
    timer = systemd_show("willos-auto-sync.timer", "ActiveState", "NextElapseUSecRealtime", "LastTriggerUSec")
    service = systemd_show("willos-auto-sync.service", "Result", "ExecMainExitTimestamp")
    cache = read_json(EFFECTIVE_CACHE, {}).get("value", {})
    gen = current_generation()
    booted = os.path.realpath("/run/booted-system")
    current = os.path.realpath("/run/current-system")
    out({
        "hostName": os.uname().nodename,
        "kernel": os.uname().release,
        "nixosVersion": Path("/run/current-system/nixos-version").read_text().strip(),
        "generation": gen,
        "rebootPending": booted != current,
        "gpu": get_path(cache, "gpu.type"),
        "git": {
            "branch": git("branch", "--show-current"),
            "behind": int(ahead_behind[0]) if len(ahead_behind) == 2 else None,
            "ahead": int(ahead_behind[1]) if len(ahead_behind) == 2 else None,
            "dirty": len([l for l in git("status", "--porcelain").splitlines() if l.strip()]),
            "lastCommit": git("log", "-1", "--format=%h %s"),
            "lastCommitAgo": git("log", "-1", "--format=%cr"),
        },
        "autoSync": {
            "timer": timer.get("ActiveState", "inactive"),
            "next": timer.get("NextElapseUSecRealtime", ""),
            "last": timer.get("LastTriggerUSec", ""),
            "result": service.get("Result", ""),
        },
        "inputs": sorted(inputs, key=lambda i: -i["ageDays"]),
        "pendingChanges": len(diff_docs(load_center(), load_desired())),
    })


def kernel_version(link):
    """/nix/store/<hash>-linux-6.18.59/bzImage -> 6.18.59"""
    try:
        store_dir = Path(os.path.realpath(link / "kernel")).parent.name
    except OSError:
        return ""
    m = re.search(r"-linux-([\w.-]+)$", store_dir)
    return m.group(1) if m else ""


def cmd_generations(_args):
    commits = {}
    for line in git("log", "--grep=Gen #", "-n", "200", "--format=%h|%s").splitlines():
        h, _, s = line.partition("|")
        m = re.search(r"Gen #(\d+)", s)
        if m:
            commits.setdefault(int(m.group(1)), {"hash": h, "subject": s})
    current = current_generation()
    gens = []
    for link in PROFILES.glob("system-*-link"):
        m = re.match(r"system-(\d+)-link", link.name)
        if not m:
            continue
        n = int(m.group(1))
        version = ""
        try:
            version = (link / "nixos-version").read_text().strip()
        except OSError:
            pass
        gens.append({
            "number": n, "current": n == current,
            "date": int(link.lstat().st_mtime), "nixosVersion": version,
            "kernel": kernel_version(link),
            "commit": commits.get(n),
        })
    out({"current": current, "generations": sorted(gens, key=lambda g: -g["number"])})


# ---------------------------------------------------------------- execução

def stream(cmd, cwd=None, env=None, phase_prefix="::willos-phase::"):
    """Executa e emite cada linha como evento JSON. Devolve o código de saída."""
    global CHILD
    proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, bufsize=1,
                            start_new_session=True)
    CHILD = proc
    for line in proc.stdout:
        line = ANSI.sub("", line.rstrip("\n"))
        if not line.strip():
            continue
        if line.startswith(phase_prefix):
            name, _, title = line[len(phase_prefix):].partition(" ")
            out({"type": "phase", "phase": name, "title": title.strip()})
        else:
            out({"type": "log", "line": line})
    code = proc.wait()
    CHILD = None
    return code


def askpass():
    found = shutil.which("willos-askpass")
    return found or os.environ.get("SUDO_ASKPASS", "")


def cmd_apply(args):
    repo = repo_dir()
    target = center_file()
    backup = target.with_name("willos-center.json.bak")
    center, desired = load_center(), load_desired()
    changes = diff_docs(center, desired)
    had_file = target.exists()

    if changes:
        if had_file:
            shutil.copy2(target, backup)
        if desired:
            write_json(target, desired)
        else:
            target.unlink(missing_ok=True)
    out({"type": "phase", "phase": "start", "title": f"{len(changes)} mudança(s) a aplicar"})

    cmd = ["bash", str(repo / "scripts/rebuild.sh"), "--gui", "--yes", "--no-app-update-check"]
    if args.mode in ("boot", "test"):
        cmd.append(f"--{args.mode}")
    if args.no_push:
        cmd.append("--no-push")
    if args.message:
        cmd.append(args.message)
    env = dict(os.environ, FLAKE_DIR=str(repo), SUDO_ASKPASS=askpass(), NO_COLOR="1", TERM="dumb")
    code = stream(cmd, cwd=repo, env=env)

    if code == 0:
        PENDING_FILE.unlink(missing_ok=True)
        backup.unlink(missing_ok=True)
        EFFECTIVE_CACHE.unlink(missing_ok=True)
        out({"type": "result", "ok": True, "generation": current_generation()})
    else:
        if changes:
            if had_file:
                os.replace(backup, target)
            else:
                target.unlink(missing_ok=True)
        out({"type": "result", "ok": False, "code": code, "cancelled": CANCELLED,
             "message": "Cancelado. As mudanças continuam na fila." if CANCELLED else
             "O rebuild falhou; as mudanças continuam na fila. Veja o log acima (completo em /tmp/willos-rebuild.log)."})
    return code


def cmd_rollback(args):
    gens = [int(p.name.split("-")[1]) for p in PROFILES.glob("system-*-link")]
    if args.generation not in gens:
        raise Fail(f"Geração {args.generation} não existe.")
    script = ("set -e; nix-env -p /nix/var/nix/profiles/system --switch-generation {n}; "
              "/nix/var/nix/profiles/system/bin/switch-to-configuration {mode}").format(
                  n=args.generation, mode="boot" if args.boot else "switch")
    out({"type": "phase", "phase": "rollback", "title": f"Voltando para a geração #{args.generation}"})
    code = stream(["pkexec", "sh", "-c", script])
    out({"type": "result", "ok": code == 0, "code": code, "generation": current_generation()})
    return code


def cmd_update_inputs(args):
    repo = repo_dir()
    before = read_json(repo / "flake.lock", {}).get("nodes", {})
    out({"type": "phase", "phase": "update", "title": "Atualizando inputs do flake"})
    code = stream(["nix", "flake", "update", *args.inputs, "--flake", str(repo)], cwd=repo)
    after = read_json(repo / "flake.lock", {}).get("nodes", {})
    changed = [{"name": n, "from": before.get(n, {}).get("locked", {}).get("rev", "")[:7],
                "to": after[n].get("locked", {}).get("rev", "")[:7]}
               for n in after if before.get(n, {}).get("locked") != after[n].get("locked")]
    out({"type": "result", "ok": code == 0, "changed": changed})
    return code


def cmd_app_updates(_args):
    script = repo_dir() / "scripts/check-app-updates.sh"
    p = run(["bash", str(script), "--report-only"], check=False)
    lines = [ANSI.sub("", l).strip() for l in p.stdout.splitlines() if l.strip()]
    updates = []
    for l in lines:
        m = re.search(r"Atualização disponível: (\S+) (\S+) → (\S+)", l)
        if m:
            updates.append({"app": m.group(1), "from": m.group(2), "to": m.group(3)})
    out({"updates": updates, "report": lines})


def cmd_timezones(_args):
    p = run(["timedatectl", "list-timezones", "--no-pager"], check=False)
    out({"timezones": p.stdout.split()})


# ---------------------------------------------------------------- CLI

def main():
    ap = argparse.ArgumentParser(prog="willosctl", description="Backend do WillOS Center")
    sub = ap.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("state", help="campos editáveis com valores efetivos e pendentes")
    s.add_argument("--refresh", action="store_true", help="reavalia o flake ignorando o cache")
    s.set_defaults(fn=cmd_state)

    sub.add_parser("status", help="visão geral do sistema").set_defaults(fn=cmd_status)
    sub.add_parser("generations", help="gerações do sistema").set_defaults(fn=cmd_generations)
    sub.add_parser("app-updates", help="updates de apps empacotados localmente").set_defaults(fn=cmd_app_updates)
    sub.add_parser("timezones", help="fusos horários disponíveis").set_defaults(fn=cmd_timezones)

    s = sub.add_parser("pending", help="fila de mudanças")
    s.add_argument("action", choices=["list", "diff", "set", "discard"])
    s.add_argument("key", nargs="?")
    s.add_argument("value", nargs="?")
    s.set_defaults(fn=cmd_pending)

    s = sub.add_parser("pkg", help="pacotes extras desta máquina")
    s.add_argument("action", choices=["search", "add", "remove", "list"])
    s.add_argument("names", nargs="*")
    s.add_argument("--scope", choices=PACKAGE_SCOPES, default="user")
    s.add_argument("--no-check", action="store_true", help="não verifica se o pacote existe")
    s.set_defaults(fn=cmd_pkg)

    s = sub.add_parser("apply", help="grava a fila e roda o rebuild (eventos JSON-lines)")
    s.add_argument("--mode", choices=["switch", "boot", "test"], default="switch")
    s.add_argument("--no-push", action="store_true")
    s.add_argument("--message", default="")
    s.set_defaults(fn=cmd_apply)

    s = sub.add_parser("rollback", help="volta para uma geração anterior (via polkit)")
    s.add_argument("generation", type=int)
    s.add_argument("--boot", action="store_true", help="só no próximo boot")
    s.set_defaults(fn=cmd_rollback)

    s = sub.add_parser("update-inputs", help="nix flake update")
    s.add_argument("inputs", nargs="*")
    s.set_defaults(fn=cmd_update_inputs)

    args = ap.parse_args()
    signal.signal(signal.SIGTERM, on_terminate)
    signal.signal(signal.SIGINT, on_terminate)
    try:
        code = args.fn(args)
    except Fail as e:
        out({"error": str(e)})
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)
    sys.exit(code or 0)


if __name__ == "__main__":
    main()
