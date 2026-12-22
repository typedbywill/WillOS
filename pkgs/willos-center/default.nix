{ lib, stdenvNoCC, makeWrapper, coreutils, python3, quickshell, willosctl }:

# WillOS Center: a interface QML (dotfiles/willos-center), o lançador e o
# askpass gráfico usado pelo `rebuild --gui`. Também traz o teclado virtual
# (keyboard.qml + keyboard/), lançado por `willos-keyboard`.
stdenvNoCC.mkDerivation {
  pname = "willos-center";
  version = "1.0";

  src = ../../dotfiles/willos-center;
  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    cfg=$out/share/willos-center
    mkdir -p $cfg $out/bin $out/share/applications $out/share/icons/hicolor/scalable/apps
    cp -r . $cfg
    cp assets/willos-logo.svg $out/share/icons/hicolor/scalable/apps/willos-center.svg

    # Lançador: reutiliza a janela aberta (via IPC) ou inicia uma nova.
    # WILLOS_CENTER_CONFIG permite rodar a QML direto do checkout (desenvolvimento).
    cat > $out/bin/willos-center <<EOF
    #!${stdenvNoCC.shell}
    cfg="\''${WILLOS_CENTER_CONFIG:-$cfg}"
    page="\''${1:-}"
    if qs -p "\$cfg/shell.qml" ipc call center show "\''${page:-inicio}" >/dev/null 2>&1; then
        hyprctl dispatch focuswindow class:willos-center >/dev/null 2>&1
        exit 0
    fi
    case "\$page" in
        sistema) export WILLOS_CENTER_PAGE=1 ;;
        aplicativos) export WILLOS_CENTER_PAGE=2 ;;
        pacotes) export WILLOS_CENTER_PAGE=3 ;;
        maquina) export WILLOS_CENTER_PAGE=4 ;;
    esac
    exec qs -n -p "\$cfg/shell.qml"
    EOF
    chmod +x $out/bin/willos-center

    # Teclado virtual: `willos-keyboard [toggle|open|close|status|watch]`. Se ainda
    # não estiver rodando, inicia o teclado em segundo plano e repete o comando.
    # `watch` fica observando os campos de texto e abre o teclado ao tocar neles.
    # WILLOS_KEYBOARD_CONFIG permite rodar a QML direto do checkout (desenvolvimento).
    cat > $out/bin/willos-keyboard <<EOF
    #!${stdenvNoCC.shell}
    cfg="\''${WILLOS_KEYBOARD_CONFIG:-$cfg}"
    cmd="\''${1:-toggle}"
    case "\$cmd" in
        show) cmd=open ;;
        hide) cmd=close ;;
        toggle|open|close) ;;
        status)
            v=\$(qs -p "\$cfg/keyboard.qml" ipc prop get keyboard shown 2>/dev/null)
            [ "\$v" = true ] && echo open || echo closed
            exit 0 ;;
        watch) exec python3 -I "\$cfg/keyboard/ime-watch.py" ;;
        *) echo "uso: willos-keyboard [toggle|open|close|status|watch]" >&2; exit 2 ;;
    esac
    mkdir -p "\''${XDG_STATE_HOME:-\$HOME/.local/state}/willos"
    call() { qs -p "\$cfg/keyboard.qml" ipc call keyboard "\$cmd" >/dev/null 2>&1; }
    call && exit 0
    [ "\$cmd" = close ] && exit 0
    qs -d -n -p "\$cfg/keyboard.qml" >/dev/null 2>&1
    for _ in \$(seq 1 40); do
        sleep 0.15
        call && exit 0
    done
    echo "willos-keyboard: não consegui iniciar o teclado" >&2
    exit 1
    EOF
    chmod +x $out/bin/willos-keyboard

    substitute ${./askpass.sh} $out/bin/willos-askpass \
      --replace-fail "@CONFIG@" "$cfg"
    sed -i '1i #!${stdenvNoCC.shell}' $out/bin/willos-askpass
    chmod +x $out/bin/willos-askpass

    for bin in willos-center willos-askpass willos-keyboard; do
      wrapProgram $out/bin/$bin \
        --prefix PATH : ${lib.makeBinPath [ quickshell willosctl coreutils python3 ]}
    done

    cat > $out/share/applications/willos-center.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=WillOS Center
    GenericName=Central de controle do sistema
    Comment=Rebuild, gerações, pacotes e configurações desta máquina
    Exec=$out/bin/willos-center
    Icon=willos-center
    Categories=System;Settings;
    Keywords=willos;nixos;rebuild;pacotes;sistema;configurações;
    StartupWMClass=willos-center
    Actions=sistema;pacotes;maquina;

    [Desktop Action sistema]
    Name=Rebuild e gerações
    Exec=$out/bin/willos-center sistema

    [Desktop Action pacotes]
    Name=Pacotes
    Exec=$out/bin/willos-center pacotes

    [Desktop Action maquina]
    Name=Configurações da máquina
    Exec=$out/bin/willos-center maquina
    EOF

    runHook postInstall
  '';

  meta = {
    description = "Central de controle nativa do WillOS (Quickshell)";
    mainProgram = "willos-center";
    platforms = lib.platforms.linux;
  };
}
