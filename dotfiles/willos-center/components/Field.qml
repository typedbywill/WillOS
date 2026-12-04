import QtQuick
import QtQuick.Layouts
import qs.services

// Campo de texto. `committed` dispara ao pressionar Enter ou sair do campo
// com um valor diferente do inicial.
Rectangle {
    id: root

    property alias text: input.text
    property string placeholder
    property string icon
    property bool password: false
    property string initial
    signal committed(string value)
    signal accepted

    function focusInput(): void {
        input.forceActiveFocus();
    }

    implicitHeight: 44
    implicitWidth: 260
    radius: Theme.radiusSmall
    color: Theme.surfaceContainerHigh
    border.width: input.activeFocus ? 2 : 1
    border.color: input.activeFocus ? Theme.primary : Theme.outlineVariant

    onInitialChanged: if (!input.activeFocus) input.text = initial

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        Icon {
            visible: root.icon !== ""
            text: root.icon
            size: 20
            color: Theme.fgMuted
        }

        TextInput {
            id: input

            Layout.fillWidth: true
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.fg
            selectionColor: Theme.primary
            selectedTextColor: Theme.fgPrimary
            clip: true
            echoMode: root.password ? TextInput.Password : TextInput.Normal
            text: root.initial

            onAccepted: {
                root.accepted();
                if (text !== root.initial)
                    root.committed(text);
            }
            onActiveFocusChanged: if (!activeFocus && text !== root.initial) root.committed(text)

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: !input.text && !input.activeFocus
                text: root.placeholder
                muted: true
            }
        }
    }
}
