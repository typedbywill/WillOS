//@ pragma AppId willos-keyboard
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.components
import qs.keyboard
import qs.services

// Teclado virtual flutuante do WillOS (estilo Caelestia / Material 3).
//   willos-keyboard [toggle|open|close]
//   qs -p .../keyboard.qml ipc call keyboard toggle
// Abre compacto no centro da tela de toque; arraste pela barra do topo.
ShellRoot {
    id: shell

    IpcHandler {
        target: "keyboard"

        // `willos-keyboard status` lê isto.
        property bool shown: Kb.shown

        function toggle(): void {
            Kb.toggle();
        }

        function open(): void {
            Kb.show();
        }

        function close(): void {
            Kb.hide();
        }

        // Troca a página: abc, sym1 ou sym2.
        function page(name: string): void {
            Kb.page = name;
        }

        // Abre ou fecha o painel de preferências.
        function settings(on: bool): void {
            Kb.settingsOpen = on;
        }

        // Toca uma tecla pelo código evdev (útil para scripts e testes).
        function key(code: int): void {
            const tok = Kb.press({ c: code });
            Qt.callLater(() => Kb.release(tok));
        }
    }

    // Tela do touchscreen; sem mapeamento, a do monitor em foco.
    readonly property var targetScreen: {
        const list = Quickshell.screens;
        const byName = n => list.find(s => s.name === n);
        const focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        return (Kb.touchOutput && byName(Kb.touchOutput)) || (focused && byName(focused)) || list[0];
    }

    PanelWindow {
        id: win

        visible: Kb.shown
        screen: shell.targetScreen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "willos-keyboard"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // A janela cobre a tela, mas só o teclado recebe toque; o resto passa direto.
        mask: Region {
            item: card
        }

        readonly property real u: Math.round(44 * KbSettings.scale)
        readonly property real gap: Math.max(3, Math.round(u * 0.11))
        readonly property real pad: Math.round(u * 0.28)

        function place(): void {
            card.x = Math.round(Math.max(0, win.width - card.width) * Kb.fx);
            card.y = Math.round(Math.max(0, win.height - card.height) * Kb.fy);
        }

        onWidthChanged: place()
        onHeightChanged: place()
        onVisibleChanged: if (visible) Qt.callLater(place)

        Rectangle {
            id: card

            width: body.implicitWidth + win.pad * 2
            height: body.implicitHeight + win.pad * 2
            radius: Math.round(win.u * 0.6)
            color: Theme.alpha(Theme.surfaceContainer, KbSettings.opacity)
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.7)
            opacity: Kb.shown ? 1 : 0

            onWidthChanged: win.place()
            onHeightChanged: win.place()

            Behavior on opacity {
                NumberAnimation { duration: 140 }
            }

            ColumnLayout {
                id: body

                x: win.pad
                y: win.pad
                spacing: Math.round(win.gap * 1.2)

                // Barra de cima: arraste por aqui. Engrenagem e fechar ficam nas pontas.
                Item {
                    id: header

                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(win.u * 0.7)
                    Layout.minimumWidth: win.u * 10 + win.gap * 9

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.round(win.u * 1.4)
                        height: 5
                        radius: 3
                        color: Theme.outline
                        opacity: 0.7
                    }

                    DragHandler {
                        id: drag

                        target: card
                        xAxis.minimum: 0
                        xAxis.maximum: Math.max(0, win.width - card.width)
                        yAxis.minimum: 0
                        yAxis.maximum: Math.max(0, win.height - card.height)
                        property bool moved: false

                        onActiveChanged: {
                            // Só grava a posição quando um arrasto de verdade termina
                            // (o handler também muda de estado ao iniciar e ao esconder).
                            if (active) {
                                moved = true;
                                return;
                            }
                            if (!moved)
                                return;
                            moved = false;
                            const rx = Math.max(1, win.width - card.width);
                            const ry = Math.max(1, win.height - card.height);
                            Kb.savePosition(Math.max(0, Math.min(1, card.x / rx)), Math.max(0, Math.min(1, card.y / ry)));
                        }
                    }

                    IconButton {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "settings"
                        onClicked: Kb.settingsOpen = !Kb.settingsOpen
                    }

                    IconButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "keyboard_hide"
                        onClicked: Kb.hide()
                    }
                }

                // Teclas
                Column {
                    id: keys

                    visible: !Kb.settingsOpen
                    Layout.alignment: Qt.AlignHCenter
                    spacing: win.gap

                    Repeater {
                        model: Kb.settingsOpen ? [] : Kb.rows()

                        delegate: Row {
                            id: line

                            required property var modelData

                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: win.gap

                            Repeater {
                                model: line.modelData

                                delegate: VKey {
                                    id: vk

                                    required property var modelData
                                    property var token: null

                                    unit: win.u
                                    gap: win.gap
                                    units: modelData.w ?? 1
                                    label: modelData.t === "shift" ? "" : Kb.labelFor(modelData)
                                    icon: modelData.t === "shift" ? (Kb.shiftState === 2 ? "keyboard_capslock" : "arrow_upward") : (modelData.icon ?? "")
                                    tone: modelData.t === "shift" || modelData.t === "mod" || modelData.t === "page" ? "mod" : (modelData.tone ?? "normal")
                                    active: modelData.t === "shift" ? Kb.shiftState > 0
                                        : modelData.t === "mod" ? Kb.modActive(modelData.name) : false
                                    locked: modelData.t === "shift" && Kb.shiftState === 2

                                    onDown: {
                                        if (modelData.t === "key")
                                            token = Kb.press(modelData);
                                        else if (modelData.t === "shift")
                                            Kb.tapShift();
                                        else if (modelData.t === "mod")
                                            Kb.tapMod(modelData.name);
                                        else if (modelData.t === "page")
                                            Kb.page = modelData.target;
                                    }

                                    onUp: {
                                        if (token) {
                                            Kb.release(token);
                                            token = null;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                KbSettingsPane {
                    visible: Kb.settingsOpen
                    Layout.fillWidth: true
                }
            }
        }
    }
}
