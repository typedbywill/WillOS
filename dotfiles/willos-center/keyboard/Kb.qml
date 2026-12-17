pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "Layouts.js" as L

// Estado e lógica do teclado virtual: página atual, modificadores "grudados"
// (Shift/Ctrl/Alt/Super), os layouts e o envio das teclas ao injetor (uinput).
Singleton {
    id: root

    property bool shown: false
    property bool settingsOpen: false
    property string page: "abc"          // abc | sym1 | sym2

    // Shift: 0 desligado, 1 só na próxima tecla, 2 travado (toque duplo).
    property int shiftState: 0
    property bool ctrl: false
    property bool alt: false
    property bool meta: false

    // Posição atual como fração do espaço livre da tela (0.5/0.5 = centro).
    property real fx: 0.5
    property real fy: 0.5

    property string systemLayout: "us"   // vindo do Hyprland (input.kb_layout)
    property string touchOutput: ""      // monitor do touchscreen ("" = monitor em foco)

    readonly property string layoutName: KbSettings.layout === "auto" ? systemLayout : KbSettings.layout
    readonly property var layout: L.layouts[layoutName] ?? L.layouts.us
    readonly property bool upper: shiftState > 0 && page === "abc"

    // ---- ciclo de vida -------------------------------------------------

    function show(): void {
        page = "abc";
        settingsOpen = false;
        clearLatches();
        fx = KbSettings.rememberPosition ? KbSettings.posX : 0.5;
        fy = KbSettings.rememberPosition ? KbSettings.posY : 0.5;
        outputProc.running = true;
        if (!injector.running)
            injector.running = true;
        shown = true;
    }

    function hide(): void {
        send("r");
        held = ({});
        clearLatches();
        shown = false;
    }

    function toggle(): void {
        shown ? hide() : show();
    }

    function clearLatches(): void {
        shiftState = 0;
        ctrl = alt = meta = false;
    }

    function savePosition(x: real, y: real): void {
        fx = x;
        fy = y;
        if (KbSettings.rememberPosition) {
            KbSettings.posX = x;
            KbSettings.posY = y;
        }
    }

    function recenter(): void {
        fx = fy = 0.5;
        KbSettings.posX = KbSettings.posY = 0.5;
    }

    // ---- teclas ----------------------------------------------------------

    // Contagem de quem está segurando cada código (várias teclas podem usar o mesmo Shift).
    property var held: ({})

    function send(line: string): void {
        if (injector.running)
            injector.write(line + "\n");
    }

    function codeDown(code: int): void {
        const n = held[code] ?? 0;
        held[code] = n + 1;
        if (n === 0)
            send("d " + code);
    }

    function codeUp(code: int): void {
        const n = held[code] ?? 0;
        if (n <= 0)
            return;
        held[code] = n - 1;
        if (n === 1)
            send("u " + code);
    }

    // Pressiona uma tecla (e os modificadores que ela exige). Devolve o que soltar depois.
    function press(spec: var): var {
        const mods = [];
        if (spec.s || (shiftState > 0 && page === "abc"))
            mods.push(42);   // Left Shift
        if (spec.a)
            mods.push(100);  // AltGr
        if (ctrl)
            mods.push(29);
        if (alt)
            mods.push(56);
        if (meta)
            mods.push(125);
        mods.forEach(m => codeDown(m));
        codeDown(spec.c);
        return { code: spec.c, mods: mods };
    }

    function release(token: var): void {
        if (!token)
            return;
        codeUp(token.code);
        token.mods.forEach(m => codeUp(m));
        // Modificadores de "uma vez" valem só para essa tecla.
        if (shiftState === 1)
            shiftState = 0;
        ctrl = alt = meta = false;
    }

    // Toque na tecla Shift: uma vez = próxima letra; duas vezes seguidas = travado.
    property double lastShiftTap: 0
    function tapShift(): void {
        const now = Date.now();
        if (shiftState === 0)
            shiftState = 1;
        else if (shiftState === 1 && now - lastShiftTap < 450)
            shiftState = 2;
        else
            shiftState = 0;
        lastShiftTap = now;
    }

    function tapMod(name: string): void {
        if (name === "ctrl")
            ctrl = !ctrl;
        else if (name === "alt")
            alt = !alt;
        else if (name === "meta")
            meta = !meta;
    }

    function modActive(name: string): bool {
        return name === "ctrl" ? ctrl : name === "alt" ? alt : name === "meta" ? meta : false;
    }

    // ---- teclas na tela ----------------------------------------------------

    function key(l: string, c: int, w: real, extra: var): var {
        return Object.assign({ t: "key", l: l, c: c, w: w }, extra ?? {});
    }

    function fromLayout(k: var, w: real): var {
        return { t: "key", l: k.l, u: k.u, c: k.c, s: k.s ?? false, a: k.a ?? false, w: w };
    }

    // Todas as linhas da página atual: cada linha é uma lista de especificações de tecla.
    function rows(): var {
        const lay = layout;
        const out = [];

        if (KbSettings.extraKeys) {
            out.push([
                key("Esc", 1, 1.25, { tone: "mod" }),
                key("Tab", 15, 1.25, { tone: "mod" }),
                { t: "mod", name: "ctrl", l: "Ctrl", w: 1.25 },
                { t: "mod", name: "alt", l: "Alt", w: 1.25 },
                key("", 105, 1.25, { icon: "arrow_back", tone: "mod" }),
                key("", 103, 1.25, { icon: "arrow_upward", tone: "mod" }),
                key("", 108, 1.25, { icon: "arrow_downward", tone: "mod" }),
                key("", 106, 1.25, { icon: "arrow_forward", tone: "mod" })
            ]);
        }

        if (page === "abc") {
            if (KbSettings.numberRow)
                out.push(lay.numbers.map(k => fromLayout(k, 1)));
            out.push(lay.letters[0].map(k => fromLayout(k, 1)));
            out.push(lay.letters[1].map(k => fromLayout(k, 1)));
            out.push([{ t: "shift", w: 1.5 }]
                .concat(lay.letters[2].map(k => fromLayout(k, 1)))
                .concat([key("", 14, 1.5, { icon: "backspace", tone: "mod" })]));
            out.push([
                { t: "page", target: "sym1", l: "?123", w: 1.5 },
                fromLayout(lay.comma, 1),
                key("", 57, 5, { icon: "space_bar" }),
                fromLayout(lay.dot, 1),
                key("", 28, 1.5, { icon: "keyboard_return", tone: "primary" })
            ]);
        } else {
            const src = page === "sym1" ? lay.sym1 : lay.sym2;
            src.forEach((row, i) => {
                let r = row.map(k => fromLayout(k, 1));
                if (i === src.length - 1)
                    r = r.concat([key("", 14, 2, { icon: "backspace", tone: "mod" })]);
                out.push(r);
            });
            out.push([
                { t: "page", target: "abc", l: "ABC", w: 1.5 },
                { t: "page", target: page === "sym1" ? "sym2" : "sym1", l: page === "sym1" ? "=\\<" : "?123", w: 1 },
                fromLayout(lay.comma, 1),
                key("", 57, 4, { icon: "space_bar" }),
                fromLayout(lay.dot, 1),
                key("", 28, 1.5, { icon: "keyboard_return", tone: "primary" })
            ]);
        }
        return out;
    }

    // Texto exibido na tecla (letras maiúsculas com Shift ligado).
    function labelFor(spec: var): string {
        if (spec.t === "key" && spec.u !== undefined && upper)
            return spec.u;
        return spec.l ?? "";
    }

    // ---- processos ---------------------------------------------------------

    Process {
        id: injector

        command: ["python3", "-I", `${Quickshell.shellDir}/keyboard/uinput-keys.py`]
        stdinEnabled: true
        stderr: SplitParser {
            onRead: data => console.warn("willos-keyboard:", data)
        }
        onExited: code => {
            if (code !== 0 && root.shown)
                console.warn("willos-keyboard: injetor encerrou com código", code);
        }
    }

    // Layout do sistema: br → ABNT2, qualquer outro → US.
    Process {
        running: true
        command: ["hyprctl", "-j", "getoption", "input:kb_layout"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const v = (JSON.parse(text).str ?? "").toLowerCase();
                    root.systemLayout = v.startsWith("br") ? "abnt2" : "us";
                } catch (e) {}
            }
        }
    }

    // Monitor do touchscreen (input.touchdevice.output); "Auto" = o monitor em foco.
    Process {
        id: outputProc

        command: ["hyprctl", "-j", "getoption", "input:touchdevice:output"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const v = (JSON.parse(text).str ?? "").trim();
                    root.touchOutput = (!v || v.toLowerCase().includes("auto")) ? "" : v;
                } catch (e) {
                    root.touchOutput = "";
                }
            }
        }
    }
}
