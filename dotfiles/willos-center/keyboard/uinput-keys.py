#!/usr/bin/env python3
"""
WillOS - injetor de teclas do teclado virtual (uinput).

Cria um teclado virtual ("WillOS Virtual Keyboard") em /dev/uinput e lê comandos
do stdin, um por linha:
    d <codigo>   pressiona a tecla (código evdev, ex.: 30 = A)
    u <codigo>   solta a tecla
    r            solta tudo o que estiver pressionado
Como são teclas reais (não texto), o layout do sistema, as teclas mortas
(acentos), o repeat e os atalhos funcionam como num teclado físico.

Precisa de acesso de escrita a /dev/uinput (grupo `uinput`). Sem acesso, avisa no
stderr e sai com código 1.
"""
import fcntl
import os
import signal
import struct
import sys
import time

UI_SET_EVBIT = 0x40045564
UI_SET_KEYBIT = 0x40045565
UI_DEV_SETUP = 0x405C5503
UI_DEV_CREATE = 0x5501
UI_DEV_DESTROY = 0x5502

EV_SYN = 0x00
EV_KEY = 0x01
SYN_REPORT = 0x00

EVENT_FORMAT = "llHHi"   # timeval (2 longs) + type + code + value
BUS_USB = 0x03


def main():
    try:
        fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
    except OSError as exc:
        print("uinput-keys: não consegui abrir /dev/uinput (%s). O usuário está no grupo uinput?" % exc,
              file=sys.stderr)
        return 1

    fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
    for code in list(range(1, 121)) + [125, 126]:
        fcntl.ioctl(fd, UI_SET_KEYBIT, code)
    name = b"WillOS Virtual Keyboard"
    setup = struct.pack("HHHH80sI", BUS_USB, 0x1209, 0x5749, 1, name, 0)
    fcntl.ioctl(fd, UI_DEV_SETUP, setup)
    fcntl.ioctl(fd, UI_DEV_CREATE)
    time.sleep(0.3)  # tempo para o compositor enxergar o dispositivo novo

    held = set()

    def emit(code, value):
        now = time.time()
        sec, usec = int(now), int((now % 1) * 1_000_000)
        os.write(fd, struct.pack(EVENT_FORMAT, sec, usec, EV_KEY, code, value))
        os.write(fd, struct.pack(EVENT_FORMAT, sec, usec, EV_SYN, SYN_REPORT, 0))

    def release_all():
        for code in sorted(held):
            emit(code, 0)
        held.clear()

    def shutdown(*_):
        try:
            release_all()
            fcntl.ioctl(fd, UI_DEV_DESTROY)
        finally:
            os._exit(0)

    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT, shutdown)

    print("ready", flush=True)
    for line in sys.stdin:
        parts = line.split()
        if not parts:
            continue
        try:
            if parts[0] == "d" and len(parts) == 2:
                code = int(parts[1])
                if code not in held:
                    held.add(code)
                    emit(code, 1)
            elif parts[0] == "u" and len(parts) == 2:
                code = int(parts[1])
                if code in held:
                    held.discard(code)
                    emit(code, 0)
            elif parts[0] == "r":
                release_all()
        except (ValueError, OSError) as exc:
            print("uinput-keys: %s" % exc, file=sys.stderr, flush=True)
    shutdown()


if __name__ == "__main__":
    sys.exit(main())
