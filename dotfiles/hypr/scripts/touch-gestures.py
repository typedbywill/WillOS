#!/usr/bin/env python3
"""
WillOS - gestos de tela sensível ao toque para o Hyprland (sem plugin).

Lê os eventos brutos (evdev) de qualquer touchscreen encontrado e troca de
workspace chamando o hyprctl. Não usa caminhos de dispositivo nem nomes de
monitor fixos: o touchscreen é detectado pelas capacidades (ABS_MT + INPUT_PROP_DIRECT)
e todas as medidas são proporções da tela.

Gestos:
  - 1 dedo, começando na borda esquerda e deslizando para dentro -> workspace anterior (m-1)
  - 1 dedo, começando na borda direita e deslizando para dentro  -> próximo workspace (m+1)
  - 3 dedos deslizando na horizontal (qualquer lugar)            -> mesmo efeito
    (direita = anterior, esquerda = próximo, como em um touchpad)
  - 1 dedo, começando na borda de baixo e deslizando para cima   -> abre/fecha o teclado virtual

O dispositivo é apenas lido, nunca capturado: o toque normal continua funcionando.
Sem touchscreen o programa fica inativo e espera um aparecer (hotplug).

Uso: touch-gestures.py [--edge 0.06] [--distance 0.15] [--max-time 0.9] [--verbose]
"""
import argparse
import fcntl
import glob
import json
import os
import select
import struct
import subprocess
import sys
import time

EV_ABS = 0x03
ABS_MT_SLOT = 0x2F
ABS_MT_POSITION_X = 0x35
ABS_MT_POSITION_Y = 0x36
ABS_MT_TRACKING_ID = 0x39
EV_SYN = 0x00
SYN_REPORT = 0x00
INPUT_PROP_DIRECT = 0x01

EVENT_FORMAT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FORMAT)


def _ioc_read(nr, size):
    # _IOC(_IOC_READ, 'E', nr, size)
    return (2 << 30) | (size << 16) | (ord("E") << 8) | nr


def _bit_set(buf, bit):
    return bool(buf[bit // 8] & (1 << (bit % 8)))


def eviocgbit(fd, ev_type, length=64):
    buf = bytearray(length)
    fcntl.ioctl(fd, _ioc_read(0x20 + ev_type, length), buf)
    return buf


def eviocgprop(fd, length=8):
    buf = bytearray(length)
    fcntl.ioctl(fd, _ioc_read(0x09, length), buf)
    return buf


def eviocgabs(fd, code):
    buf = bytearray(24)
    fcntl.ioctl(fd, _ioc_read(0x40 + code, 24), buf)
    _value, minimum, maximum, _fuzz, _flat, _res = struct.unpack("iiiiii", buf)
    return minimum, maximum


def find_touchscreens(skip=()):
    found = []
    denied = False
    for path in sorted(glob.glob("/dev/input/event*")):
        if path in skip:
            continue
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        except PermissionError:
            denied = True
            continue
        except OSError:
            continue
        try:
            abs_bits = eviocgbit(fd, EV_ABS)
            props = eviocgprop(fd)
            if (_bit_set(abs_bits, ABS_MT_POSITION_X)
                    and _bit_set(abs_bits, ABS_MT_POSITION_Y)
                    and _bit_set(props, INPUT_PROP_DIRECT)):
                x = eviocgabs(fd, ABS_MT_POSITION_X)
                y = eviocgabs(fd, ABS_MT_POSITION_Y)
                found.append((fd, path, x, y))
                continue
        except OSError:
            pass
        os.close(fd)
    return found, denied


class Finger:
    __slots__ = ("x0", "y0", "x", "y", "t0")

    def __init__(self, x, y, t):
        self.x0 = self.x = x
        self.y0 = self.y = y
        self.t0 = t


class Tracker:
    """Acompanha os dedos de um touchscreen (protocolo multitouch tipo B)."""

    def __init__(self, x_range, y_range):
        self.x_range = x_range
        self.y_range = y_range
        self.slot = 0
        self.fingers = {}      # slot -> Finger
        self.pending = {}      # slot -> {"x":, "y":, "down": bool} desde o último SYN
        self.peak = 0          # máximo de dedos simultâneos no gesto atual
        self.session = {}      # slot -> Finger (cópia do gesto inteiro, até todos soltarem)

    def _norm(self, value, rng):
        lo, hi = rng
        return 0.0 if hi == lo else (value - lo) / (hi - lo)

    def feed(self, ev_type, code, value, now):
        """Retorna um gesto ('prev'/'next', motivo) ao soltar o último dedo, ou None."""
        if ev_type == EV_ABS:
            if code == ABS_MT_SLOT:
                self.slot = value
            elif code == ABS_MT_TRACKING_ID:
                p = self.pending.setdefault(self.slot, {})
                p["down"] = value != -1
            elif code == ABS_MT_POSITION_X:
                self.pending.setdefault(self.slot, {})["x"] = self._norm(value, self.x_range)
            elif code == ABS_MT_POSITION_Y:
                self.pending.setdefault(self.slot, {})["y"] = self._norm(value, self.y_range)
            return None
        if ev_type == EV_SYN and code == SYN_REPORT:
            return self._commit(now)
        return None

    def _commit(self, now):
        result = None
        for slot, p in self.pending.items():
            if p.get("down") is False:
                f = self.fingers.pop(slot, None)
                if f is not None:
                    self.session[slot] = f
                continue
            f = self.fingers.get(slot)
            if f is None and "x" in p and "y" in p:
                f = Finger(p["x"], p["y"], now)
                self.fingers[slot] = f
                self.session[slot] = f
            elif f is not None:
                f.x = p.get("x", f.x)
                f.y = p.get("y", f.y)
        self.pending.clear()
        self.peak = max(self.peak, len(self.fingers))
        if not self.fingers and self.session:
            result = ("done", dict(self.session), self.peak, now)
            self.session.clear()
            self.peak = 0
        return result


def classify(fingers, peak, now, edge, distance, max_time):
    """Decide o gesto de um toque finalizado. Devolve ('prev'|'next', motivo) ou None."""
    if peak == 1 and len(fingers) == 1:
        f = next(iter(fingers.values()))
        dx, dy = f.x - f.x0, f.y - f.y0
        if now - f.t0 > max_time:
            return None
        # Borda de baixo, deslizando para cima: abre/fecha o teclado virtual.
        if f.y0 >= 1 - edge and dy < 0 and abs(dy) >= distance and abs(dy) >= 2 * abs(dx):
            return "keyboard", "borda inferior"
        if abs(dx) < distance or abs(dx) < 2 * abs(dy):
            return None
        if f.x0 <= edge and dx > 0:
            return "prev", "borda esquerda"
        if f.x0 >= 1 - edge and dx < 0:
            return "next", "borda direita"
        return None
    if peak == 3 and len(fingers) >= 3:
        dxs = [f.x - f.x0 for f in fingers.values()]
        dys = [f.y - f.y0 for f in fingers.values()]
        dx, dy = sum(dxs) / len(dxs), sum(dys) / len(dys)
        t0 = min(f.t0 for f in fingers.values())
        if now - t0 > max_time * 1.5 or abs(dx) < distance or abs(dx) < 2 * abs(dy):
            return None
        return ("prev", "3 dedos") if dx > 0 else ("next", "3 dedos")
    return None


def touch_output():
    """Monitor ao qual o touchscreen está associado (input.touchdevice.output).

    Devolve None quando não há mapeamento ("Auto"), e aí vale o monitor em foco.
    """
    try:
        raw = subprocess.run(["hyprctl", "-j", "getoption", "input:touchdevice:output"],
                             capture_output=True, text=True, timeout=3).stdout
        name = json.loads(raw).get("str", "").strip()
    except (OSError, subprocess.SubprocessError, ValueError):
        return None
    if not name or name.strip("[]").lower() in ("auto", "current"):
        return None
    return name


def hypr_dispatch(expr):
    return subprocess.run(["hyprctl", "dispatch", expr], capture_output=True,
                          text=True, timeout=3).stdout.strip()


def toggle_keyboard(verbose):
    # Sem esperar: na primeira vez o teclado leva um instante para iniciar.
    try:
        subprocess.Popen(["willos-keyboard", "toggle"], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError as exc:
        print("touch-gestures: não consegui chamar o willos-keyboard: %s" % exc, file=sys.stderr)
        return
    if verbose:
        print("touch-gestures: willos-keyboard toggle", flush=True)


def switch_workspace(direction, verbose):
    target = "m-1" if direction == "prev" else "m+1"
    try:
        # O foco segue o mouse, então "m±1" agiria no monitor errado: foca antes
        # o monitor onde fica o touchscreen.
        output = touch_output()
        if output:
            hypr_dispatch('hl.dsp.focus({ monitor = %s })' % json.dumps(output))
        out = hypr_dispatch('hl.dsp.focus({ workspace = "%s" })' % target)
    except (OSError, subprocess.SubprocessError) as exc:
        print("touch-gestures: falha ao chamar hyprctl: %s" % exc, file=sys.stderr)
        return
    if verbose or out != "ok":
        print("touch-gestures: %s em %s -> %s" % (target, output or "monitor em foco", out), flush=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--edge", type=float, default=0.06, help="largura da zona de borda (proporção da tela)")
    ap.add_argument("--distance", type=float, default=0.15, help="deslocamento mínimo (proporção da tela)")
    ap.add_argument("--max-time", type=float, default=0.9, help="duração máxima do gesto de 1 dedo (s)")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    trackers = {}   # fd -> Tracker
    paths = {}      # fd -> caminho do dispositivo
    warned = False
    last_scan = 0.0

    def scan():
        nonlocal warned
        devices, denied = find_touchscreens(skip=set(paths.values()))
        for fd, path, xr, yr in devices:
            trackers[fd] = Tracker(xr, yr)
            paths[fd] = path
            print("touch-gestures: usando %s" % path, flush=True)
        if denied and not trackers and not warned:
            print("touch-gestures: sem permissão em /dev/input (grupo input?)", file=sys.stderr)
            warned = True

    def drop(fd):
        print("touch-gestures: dispositivo removido (%s)" % paths.get(fd), flush=True)
        trackers.pop(fd, None)
        paths.pop(fd, None)
        try:
            os.close(fd)
        except OSError:
            pass

    # Sem touchscreen os controles de toque ficam inativos: o programa só espera
    # (e reconsulta a cada 3 s), então plugar/desplugar a tela funciona sem reiniciar.
    while True:
        now = time.monotonic()
        if now - last_scan >= 3.0:
            scan()
            last_scan = now
        if not trackers:
            time.sleep(1.0)
            continue
        ready, _, _ = select.select(list(trackers), [], [], 1.0)
        for fd in ready:
            try:
                data = os.read(fd, EVENT_SIZE * 64)
            except BlockingIOError:
                continue
            except OSError:
                drop(fd)
                continue
            now = time.monotonic()
            for i in range(0, len(data) - EVENT_SIZE + 1, EVENT_SIZE):
                _s, _us, ev_type, code, value = struct.unpack(EVENT_FORMAT, data[i:i + EVENT_SIZE])
                done = trackers[fd].feed(ev_type, code, value, now)
                if done is None:
                    continue
                _tag, fingers, peak, end = done
                gesture = classify(fingers, peak, end, args.edge, args.distance, args.max_time)
                if args.verbose:
                    print("touch-gestures: fim do toque (dedos=%d) -> %s" % (peak, gesture), flush=True)
                if gesture and gesture[0] == "keyboard":
                    toggle_keyboard(args.verbose)
                elif gesture:
                    switch_workspace(gesture[0], args.verbose)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
