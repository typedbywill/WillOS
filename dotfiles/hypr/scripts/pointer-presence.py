#!/usr/bin/env python3
"""
WillOS - visibilidade do cursor conforme os dispositivos conectados.

  - Há um mouse/touchpad de verdade conectado: o cursor fica SEMPRE visível,
    inclusive ao usar a tela de toque (cursor.hide_on_touch = false).
  - Não há nenhum dispositivo apontador: o cursor some ao tocar na tela
    (cursor.hide_on_touch = true), como numa tela de toque pura.

Detecta plug/unplug sozinho (consulta periódica ao udev); não usa nomes de
dispositivo nem de monitor fixos. Dispositivos virtuais (uinput, ex.: Sunshine)
não contam como mouse; mouse Bluetooth (uhid) conta.

Uso: pointer-presence.py [--interval 2] [--verbose]
"""
import argparse
import glob
import json
import subprocess
import sys
import time


def udev_props(node):
    try:
        out = subprocess.run(["udevadm", "info", "-q", "property", "-n", node],
                             capture_output=True, text=True, timeout=3).stdout
        path = subprocess.run(["udevadm", "info", "-q", "path", "-n", node],
                              capture_output=True, text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return None, ""
    props = dict(line.split("=", 1) for line in out.splitlines() if "=" in line)
    return props, path


def has_real_pointer(cache):
    """True se existir mouse/touchpad físico (ou Bluetooth). `cache` evita reconsultar o udev."""
    nodes = sorted(glob.glob("/dev/input/event*"))
    found = False
    for node in nodes:
        if node not in cache:
            props, path = udev_props(node)
            if props is None:
                continue
            is_pointer = (props.get("ID_INPUT_MOUSE") == "1" or props.get("ID_INPUT_TOUCHPAD") == "1")
            is_touchscreen = props.get("ID_INPUT_TOUCHSCREEN") == "1"
            is_uinput = path.startswith("/devices/virtual/input/")
            cache[node] = is_pointer and not is_touchscreen and not is_uinput
        found = found or cache[node]
    # esquece nós que sumiram (o número do eventN pode ser reaproveitado)
    for node in list(cache):
        if node not in nodes:
            del cache[node]
    return found


def hide_on_touch_now():
    try:
        raw = subprocess.run(["hyprctl", "-j", "getoption", "cursor:hide_on_touch"],
                             capture_output=True, text=True, timeout=3).stdout
        return json.loads(raw).get("bool")
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def set_hide_on_touch(value):
    expr = "hl.config({ cursor = { hide_on_touch = %s } })" % ("true" if value else "false")
    try:
        return subprocess.run(["hyprctl", "eval", expr], capture_output=True,
                              text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return "erro: %s" % exc


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--interval", type=float, default=2.0, help="segundos entre verificações")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    cache = {}
    last_pointer = None
    while True:
        pointer = has_real_pointer(cache)
        want = not pointer                      # sem mouse: esconder o cursor ao tocar
        # Também reaplica se um reload do Hyprland desfez o valor.
        if pointer != last_pointer or hide_on_touch_now() != want:
            result = set_hide_on_touch(want)
            if args.verbose or result != "ok":
                print("pointer-presence: mouse=%s -> hide_on_touch=%s (%s)" % (pointer, want, result), flush=True)
            last_pointer = pointer
        time.sleep(args.interval)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
