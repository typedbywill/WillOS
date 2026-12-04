import QtQuick
import QtQuick.Layouts
import qs.services

// Diálogo modal simples. Use open(título, texto, rótulo, perigoso, callback).
Rectangle {
    id: root

    property string title
    property string message
    property string confirmText: "Confirmar"
    property bool danger: false
    property var onConfirm: null

    function open(t: string, m: string, c: string, d: bool, cb: var): void {
        title = t;
        message = m;
        confirmText = c;
        danger = d;
        onConfirm = cb;
        visible = true;
    }

    visible: false
    color: Theme.alpha(Theme.surfaceContainerLowest, 0.6)

    MouseArea {
        anchors.fill: parent
        onClicked: root.visible = false
    }

    // Absorve cliques no cartão para não fechar o diálogo.
    MouseArea {
        anchors.fill: dialogCard
    }

    Card {
        id: dialogCard

        anchors.centerIn: parent
        width: 440
        color: Theme.surfaceContainerHigh
        radius: Theme.radiusLarge
        padding: 24
        spacing: 16

        Icon {
            Layout.alignment: Qt.AlignHCenter
            text: root.danger ? "warning" : "help"
            size: 28
            color: root.danger ? Theme.error : Theme.primary
        }

        Label {
            Layout.fillWidth: true
            text: root.title
            size: 22
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        Label {
            Layout.fillWidth: true
            text: root.message
            muted: true
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            horizontalAlignment: Text.AlignHCenter
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 8
            spacing: 8

            Button {
                kind: "text"
                text: "Cancelar"
                onClicked: root.visible = false
            }

            Button {
                kind: root.danger ? "danger" : "filled"
                text: root.confirmText
                onClicked: {
                    root.visible = false;
                    if (root.onConfirm)
                        root.onConfirm();
                }
            }
        }
    }
}
