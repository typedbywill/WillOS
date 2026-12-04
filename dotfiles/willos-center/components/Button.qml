import QtQuick
import QtQuick.Layouts
import qs.services

// Botão Material 3: filled, tonal, outlined, text ou danger.
Rectangle {
    id: root

    property string text
    property string icon
    property string kind: "filled"
    property bool busy: false
    signal clicked

    readonly property color fg: kind === "filled" ? Theme.fgPrimary
        : kind === "tonal" ? Theme.fgSecondaryContainer
        : kind === "danger" ? Theme.fgErrorContainer
        : Theme.primary
    readonly property color bg: kind === "filled" ? Theme.primary
        : kind === "tonal" ? Theme.secondaryContainer
        : kind === "danger" ? Theme.errorContainer
        : "transparent"

    implicitHeight: 40
    implicitWidth: row.implicitWidth + (text ? 32 : 16)
    radius: height / 2
    color: bg
    border.width: kind === "outlined" ? 1 : 0
    border.color: Theme.outlineVariant
    opacity: enabled ? 1 : 0.45

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: root.fg
        opacity: mouse.pressed ? 0.16 : mouse.containsMouse ? 0.08 : 0

        Behavior on opacity {
            NumberAnimation { duration: 120 }
        }
    }

    RowLayout {
        id: row

        anchors.centerIn: parent
        spacing: 8

        Icon {
            id: spinIcon

            visible: root.icon !== "" || root.busy
            text: root.busy ? "progress_activity" : root.icon
            size: 20
            color: root.fg

            RotationAnimation on rotation {
                running: root.busy
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
                // Ao parar, volta o ícone para a posição normal.
                onRunningChanged: if (!running) spinIcon.rotation = 0
            }
        }

        Label {
            visible: root.text !== ""
            text: root.text
            color: root.fg
            weight: Font.Medium
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: root.enabled && !root.busy
        onClicked: root.clicked()
    }
}
