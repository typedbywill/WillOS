import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

// Painel de preferências do teclado virtual (abre pela engrenagem do teclado).
ColumnLayout {
    id: root

    spacing: 12

    component Row2: RowLayout {
        property string title
        property string hint

        Layout.fillWidth: true
        spacing: 16
    }

    // Rótulo da linha: um Item (e não um layout) para poder esticar até o controle.
    component RowLabel: Item {
        property string title
        property string hint

        implicitWidth: col.implicitWidth
        implicitHeight: col.implicitHeight

        Column {
            id: col

            Text {
                text: parent.parent.title
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.Medium
            }

            Text {
                visible: parent.parent.hint !== ""
                text: parent.parent.hint
                color: Theme.fgMuted
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
    }

    Text {
        text: "Teclado virtual"
        color: Theme.fg
        font.family: Theme.font
        font.pixelSize: 18
        font.weight: Font.DemiBold
    }

    Row2 {
        Layout.fillWidth: true
        RowLabel { Layout.fillWidth: true; title: "Tamanho"; hint: Math.round(KbSettings.scale * 100) + "%" }
        KbSlider {
            Layout.alignment: Qt.AlignRight
            from: 0.7
            to: 1.7
            value: KbSettings.scale
            onMoved: v => KbSettings.scale = Math.round(v * 20) / 20
        }
    }

    Row2 {
        Layout.fillWidth: true
        RowLabel { Layout.fillWidth: true; title: "Opacidade"; hint: Math.round(KbSettings.opacity * 100) + "%" }
        KbSlider {
            Layout.alignment: Qt.AlignRight
            from: 0.5
            to: 1
            value: KbSettings.opacity
            onMoved: v => KbSettings.opacity = Math.round(v * 20) / 20
        }
    }

    Row2 {
        Layout.fillWidth: true
        RowLabel { Layout.fillWidth: true; title: "Layout"; hint: "Automático segue o do sistema" }
        Segmented {
            Layout.alignment: Qt.AlignRight
            value: KbSettings.layout
            options: [
                { value: "auto", label: "Auto" },
                { value: "abnt2", label: "ABNT2" },
                { value: "us", label: "US" }
            ]
            onPicked: v => KbSettings.layout = v
        }
    }

    Row2 {
        Layout.fillWidth: true
        RowLabel { Layout.fillWidth: true; title: "Abrir ao tocar num campo"; hint: "Só com toque; fecha ao sair do campo" }
        Toggle {
            Layout.alignment: Qt.AlignRight
            checked: KbSettings.autoShow
            onToggled: v => KbSettings.autoShow = v
        }
    }

    Row2 {
        Layout.fillWidth: true
        RowLabel { Layout.fillWidth: true; title: "Linha de números" }
        Toggle {
            Layout.alignment: Qt.AlignRight
            checked: KbSettings.numberRow
            onToggled: v => KbSettings.numberRow = v
        }
    }

    Row2 {
        Layout.fillWidth: true
        RowLabel { Layout.fillWidth: true; title: "Teclas extras"; hint: "Esc, Tab, Ctrl, Alt e setas" }
        Toggle {
            Layout.alignment: Qt.AlignRight
            checked: KbSettings.extraKeys
            onToggled: v => KbSettings.extraKeys = v
        }
    }

    Row2 {
        Layout.fillWidth: true
        RowLabel { Layout.fillWidth: true; title: "Lembrar posição"; hint: "Desligado, abre sempre no centro" }
        Toggle {
            Layout.alignment: Qt.AlignRight
            checked: KbSettings.rememberPosition
            onToggled: v => KbSettings.rememberPosition = v
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 10

        Button {
            text: "Centralizar"
            icon: "center_focus_strong"
            kind: "tonal"
            onClicked: Kb.recenter()
        }

        Item {
            Layout.fillWidth: true
        }

        Button {
            text: "Pronto"
            icon: "check"
            kind: "filled"
            onClicked: Kb.settingsOpen = false
        }
    }
}
