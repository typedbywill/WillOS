import QtQuick
import qs.services

Rectangle {
    id: root

    property string icon
    property color tint: Theme.fgMuted
    property string tooltip
    signal clicked

    implicitWidth: 36
    implicitHeight: 36
    radius: width / 2
    color: mouse.pressed ? Theme.alpha(tint, 0.18) : mouse.containsMouse ? Theme.alpha(tint, 0.1) : "transparent"
    opacity: enabled ? 1 : 0.4

    Icon {
        anchors.centerIn: parent
        text: root.icon
        size: 20
        color: root.tint
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
