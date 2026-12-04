//@ pragma AppId willos-askpass
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1

// Diálogo de senha para `sudo -A` (SUDO_ASKPASS). O wrapper willos-askpass
// cria um FIFO privado e lê a senha dele; nada é gravado em disco.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.components
import qs.services

ShellRoot {
    id: root

    readonly property string fifo: Quickshell.env("WILLOS_ASKPASS_FIFO") ?? ""
    readonly property string prompt: Quickshell.env("WILLOS_ASKPASS_PROMPT") || "Senha de administrador"
    property bool finished: false
    property string answer

    function finish(password: string): void {
        if (finished)
            return;
        finished = true;
        answer = password;
        writer.command = ["sh", "-c", 'cat > "$1"', "sh", fifo];
        writer.running = true;
    }

    // Entrega a resposta ao FIFO pelo stdin de um `cat` (nunca por argumento,
    // que ficaria visível em /proc). Resposta vazia = cancelado.
    Process {
        id: writer

        stdinEnabled: true
        onStarted: {
            write(root.answer.length ? root.answer + "\n" : "");
            root.answer = "";
            stdinEnabled = false;
        }
        onExited: Qt.quit()
    }

    FloatingWindow {
        title: "WillOS • Autenticação"
        implicitWidth: 440
        implicitHeight: 300
        minimumSize: Qt.size(440, 300)
        maximumSize: Qt.size(440, 300)
        color: Theme.surfaceContainerHigh

        onVisibleChanged: if (!visible) root.finish("")

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 14

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 56
                implicitHeight: 56
                radius: 28
                color: Theme.primaryContainer

                Icon {
                    anchors.centerIn: parent
                    text: "lock"
                    filled: true
                    size: 28
                    color: Theme.fgPrimaryContainer
                }
            }

            Label {
                Layout.alignment: Qt.AlignHCenter
                text: "O WillOS Center precisa de permissão"
                size: 18
                weight: Font.Bold
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.prompt.replace(/^\[sudo\]\s*/, "")
                muted: true
            }

            Field {
                id: pw

                Layout.fillWidth: true
                password: true
                icon: "key"
                placeholder: "Senha"
                onAccepted: root.finish(text)
            }

            // O foco só pega depois que a janela é mapeada pelo compositor.
            Timer {
                running: true
                interval: 150
                onTriggered: pw.focusInput()
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8

                Button {
                    kind: "text"
                    text: "Cancelar"
                    onClicked: root.finish("")
                }

                Button {
                    text: "Autorizar"
                    icon: "verified_user"
                    onClicked: root.finish(pw.text)
                }
            }
        }
    }
}
