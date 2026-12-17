import QtQuick
import qs.services

// Controle deslizante Material 3 (toque e mouse).
Item {
    id: root

    property real from: 0
    property real to: 1
    property real value: 0
    signal moved(real value)

    implicitWidth: 220
    implicitHeight: 36

    readonly property real ratio: (Math.max(from, Math.min(to, value)) - from) / (to - from)

    function setFromX(x: real): void {
        const r = Math.max(0, Math.min(1, (x - handle.width / 2) / (width - handle.width)));
        root.moved(from + r * (to - from));
    }

    Rectangle {
        id: track

        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6
        radius: 3
        color: Theme.surfaceContainerHighest

        Rectangle {
            width: handle.x + handle.width / 2
            height: parent.height
            radius: 3
            color: Theme.primary
        }
    }

    Rectangle {
        id: handle

        anchors.verticalCenter: parent.verticalCenter
        x: root.ratio * (root.width - width)
        width: 22
        height: 22
        radius: 11
        color: Theme.primary
        border.width: ma.pressed ? 4 : 0
        border.color: Theme.alpha(Theme.primary, 0.3)
    }

    MouseArea {
        id: ma

        anchors.fill: parent
        onPressed: mouse => root.setFromX(mouse.x)
        onPositionChanged: mouse => root.setFromX(mouse.x)
    }
}
