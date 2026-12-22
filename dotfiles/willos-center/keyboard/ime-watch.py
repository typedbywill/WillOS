#!/usr/bin/env python3
"""
WillOS - abre o teclado virtual sozinho ao tocar num campo de texto.

Registra-se no Hyprland como método de entrada (zwp_input_method_v2) só para
saber quando um campo de texto ganha ou perde foco; nunca digita nem captura
teclas. Não usa bibliotecas externas (fala o protocolo Wayland direto).

Regras:
  - abre apenas se o campo foi ativado logo depois de um TOQUE na tela (com mouse
    ou teclado físico o teclado virtual não aparece);
  - fecha ao sair do campo, mas só se foi ele mesmo quem abriu (um teclado aberto
    à mão pelo atalho continua aberto);
  - a preferência "Abrir ao tocar num campo de texto" (autoShow, em
    ~/.local/state/willos/keyboard.json) liga e desliga tudo.

Os apps precisam falar text-input-v3 (GTK, Qt, Firefox, ...). Apps Electron/
Chromium só falam com a flag --enable-wayland-ime.

Uso: ime-watch.py [--verbose] [--no-touch-check]
"""
import argparse
import fcntl
import glob
import json
import os
import select
import socket
import struct
import subprocess
import sys
import time

TOUCH_WINDOW = 2.5     # s: o campo precisa ativar até este tempo depois de um toque
CLOSE_DELAY = 0.6      # s: espera antes de fechar (trocar de campo desativa e reativa)

EV_ABS = 0x03
ABS_MT_POSITION_X = 0x35
ABS_MT_POSITION_Y = 0x36
INPUT_PROP_DIRECT = 0x01
EVENT_SIZE = struct.calcsize("llHHi")


# ---------------------------------------------------------------- Wayland (fio)

def pack_string(s):
    b = s.encode() + b"\0"
    return struct.pack("I", len(b)) + b + b"\0" * ((4 - len(b) % 4) % 4)


def read_string(body, off):
    (n,) = struct.unpack_from("I", body, off)
    text = body[off + 4:off + 4 + n - 1].decode(errors="replace")
    return text, off + 4 + ((n + 3) & ~3)


class Wayland:
    def __init__(self):
        runtime = os.environ.get("XDG_RUNTIME_DIR", "")
        name = os.environ.get("WAYLAND_DISPLAY", "wayland-1")
        path = name if name.startswith("/") else os.path.join(runtime, name)
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.connect(path)
        self.buf = b""
        self.next_id = 2

    def alloc(self):
        i = self.next_id
        self.next_id += 1
        return i

    def send(self, obj, opcode, payload=b""):
        self.sock.sendall(struct.pack("II", obj, ((8 + len(payload)) << 16) | opcode) + payload)

    def read(self):
        """Lê o que chegou e devolve [(objeto, opcode, corpo)]."""
        data = self.sock.recv(65536)
        if not data:
            raise ConnectionError("o Hyprland fechou a conexão")
        self.buf += data
        out = []
        while len(self.buf) >= 8:
            obj, word = struct.unpack("II", self.buf[:8])
            size, opcode = word >> 16, word & 0xFFFF
            if size < 8 or len(self.buf) < size:
                break
            out.append((obj, opcode, self.buf[8:size]))
            self.buf = self.buf[size:]
        return out


def check_display_error(obj, opcode, body):
    if obj == 1 and opcode == 0:   # wl_display.error
        _oid, code = struct.unpack_from("II", body, 0)
        msg, _ = read_string(body, 8)
        raise RuntimeError("erro do Wayland %d: %s" % (code, msg))


def connect_input_method(w):
    registry = w.alloc()
    w.send(1, 1, struct.pack("I", registry))          # wl_display.get_registry
    callback = w.alloc()
    w.send(1, 0, struct.pack("I", callback))          # wl_display.sync
    globs, done = {}, False
    while not done:
        for obj, op, body in w.read():
            check_display_error(obj, op, body)
            if obj == registry and op == 0:           # wl_registry.global
                (name,) = struct.unpack_from("I", body, 0)
                iface, off = read_string(body, 4)
                (ver,) = struct.unpack_from("I", body, off)
                globs.setdefault(iface, (name, ver))
            elif obj == callback and op == 0:
                done = True
    for need in ("wl_seat", "zwp_input_method_manager_v2"):
        if need not in globs:
            return None, "o compositor não oferece %s" % need

    def bind(iface, version):
        name, offered = globs[iface]
        oid = w.alloc()
        w.send(registry, 0, struct.pack("I", name) + pack_string(iface)
               + struct.pack("II", min(version, offered), oid))
        return oid

    seat = bind("wl_seat", 1)
    manager = bind("zwp_input_method_manager_v2", 1)
    im = w.alloc()
    w.send(manager, 0, struct.pack("II", seat, im))   # get_input_method(seat, id)
    return im, None


# ---------------------------------------------------------------- toque

def find_touchscreens(skip=()):
    found = []
    for path in sorted(glob.glob("/dev/input/event*")):
        if path in skip:
            continue
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        except OSError:
            continue
        try:
            abs_bits = bytearray(64)
            fcntl.ioctl(fd, (2 << 30) | (64 << 16) | (ord("E") << 8) | (0x20 + EV_ABS), abs_bits)
            props = bytearray(8)
            fcntl.ioctl(fd, (2 << 30) | (8 << 16) | (ord("E") << 8) | 0x09, props)
            bit = lambda buf, b: bool(buf[b // 8] & (1 << (b % 8)))
            if bit(abs_bits, ABS_MT_POSITION_X) and bit(abs_bits, ABS_MT_POSITION_Y) and bit(props, INPUT_PROP_DIRECT):
                found.append((fd, path))
                continue
        except OSError:
            pass
        os.close(fd)
    return found


# ---------------------------------------------------------------- teclado

def auto_show_enabled():
    path = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                        "willos", "keyboard.json")
    try:
        with open(path) as f:
            return bool(json.load(f).get("autoShow", True))
    except (OSError, ValueError):
        return True


def keyboard_is_open():
    try:
        out = subprocess.run(["willos-keyboard", "status"], capture_output=True, text=True, timeout=4).stdout
    except (OSError, subprocess.SubprocessError):
        return False
    return out.strip() == "open"


def keyboard(cmd):
    try:
        subprocess.Popen(["willos-keyboard", cmd], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError as exc:
        print("ime-watch: não consegui chamar o willos-keyboard: %s" % exc, file=sys.stderr, flush=True)


# ---------------------------------------------------------------- principal

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--verbose", action="store_true")
    ap.add_argument("--no-touch-check", action="store_true", help="abre mesmo sem toque (só para testes)")
    args = ap.parse_args()
    log = (lambda *a: print("ime-watch:", *a, flush=True)) if args.verbose else (lambda *a: None)

    try:
        w = Wayland()
        im, why = connect_input_method(w)
    except (OSError, RuntimeError, ConnectionError) as exc:
        print("ime-watch: %s" % exc, file=sys.stderr)
        return 1
    if im is None:
        print("ime-watch: %s; encerrando." % why, file=sys.stderr)
        return 0

    touch = {}                 # fd -> caminho
    last_touch = 0.0
    last_scan = 0.0
    active = False
    pend_act = pend_deact = False
    auto_opened = False
    close_at = None

    while True:
        now = time.monotonic()
        if now - last_scan >= 5.0:
            for fd, path in find_touchscreens(skip=set(touch.values())):
                touch[fd] = path
                log("monitorando toque em", path)
            last_scan = now

        timeout = 1.0
        if close_at is not None:
            timeout = max(0.0, min(timeout, close_at - now))
        ready, _, _ = select.select([w.sock] + list(touch), [], [], timeout)

        for fd in ready:
            if fd is w.sock:
                try:
                    events = w.read()
                except (OSError, ConnectionError) as exc:
                    print("ime-watch: %s" % exc, file=sys.stderr)
                    return 1
                for obj, op, body in events:
                    try:
                        check_display_error(obj, op, body)
                    except RuntimeError as exc:
                        print("ime-watch: %s" % exc, file=sys.stderr)
                        return 1
                    if obj != im:
                        continue
                    if op == 0:                       # activate
                        pend_act = True
                    elif op == 1:                     # deactivate
                        pend_deact = True
                    elif op == 6:                     # unavailable
                        print("ime-watch: já existe outro método de entrada ativo; encerrando.", file=sys.stderr)
                        return 0
                    elif op == 5:                     # done: aplica o estado
                        was = active
                        if pend_act:
                            active = True
                        elif pend_deact:
                            active = False
                        pend_act = pend_deact = False
                        if active and not was:
                            recent = args.no_touch_check or (time.monotonic() - last_touch) <= TOUCH_WINDOW
                            log("campo de texto ativo; toque recente:", recent)
                            close_at = None
                            if recent and auto_show_enabled() and not keyboard_is_open():
                                keyboard("open")
                                auto_opened = True
                                log("abrindo o teclado")
                        elif was and not active:
                            log("campo de texto saiu de foco")
                            if auto_opened:
                                close_at = time.monotonic() + CLOSE_DELAY
            else:
                try:
                    data = os.read(fd, EVENT_SIZE * 64)
                except BlockingIOError:
                    continue
                except OSError:
                    os.close(fd)
                    touch.pop(fd, None)
                    continue
                if data:
                    last_touch = time.monotonic()

        if close_at is not None and time.monotonic() >= close_at:
            close_at = None
            if auto_opened and not active:
                keyboard("close")
                auto_opened = False
                log("fechando o teclado")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
