pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Preferências do teclado virtual, gravadas em ~/.local/state/willos/keyboard.json
// (arquivo local da máquina, fora do Git). Qualquer mudança é salva na hora.
Singleton {
    id: root

    // Tamanho do teclado: 1.0 é o compacto padrão.
    property alias scale: adapter.scale
    // Opacidade do fundo do teclado (0.5 a 1.0).
    property alias opacity: adapter.opacity
    // "auto" segue o layout do sistema; ou "abnt2" / "us".
    property alias layout: adapter.layout
    // Linha de números (1 2 3 ...) acima das letras.
    property alias numberRow: adapter.numberRow
    // Linha extra: Esc, Tab, Ctrl, Alt e setas.
    property alias extraKeys: adapter.extraKeys
    // Lembrar onde o teclado foi deixado; desligado, abre sempre no centro.
    property alias rememberPosition: adapter.rememberPosition
    // Abrir sozinho ao tocar num campo de texto (e fechar ao sair dele).
    property alias autoShow: adapter.autoShow
    // Posição lembrada, como fração do espaço livre da tela (0 a 1).
    property alias posX: adapter.posX
    property alias posY: adapter.posY

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/willos/keyboard.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: adapter

            property real scale: 1.0
            property real opacity: 0.96
            property string layout: "auto"
            property bool numberRow: false
            property bool extraKeys: false
            property bool rememberPosition: true
            property bool autoShow: true
            property real posX: 0.5
            property real posY: 0.5
        }
    }
}
