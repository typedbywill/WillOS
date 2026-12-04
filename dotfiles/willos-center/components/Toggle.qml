import QtQuick
import qs.services

// Switch Material 3.
Item {
    id: root

    property bool checked
    signal toggled(bool value)

    implicitWidth: 52
    implicitHeight: 32

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.primary : Theme.surfaceContainerHighest
        border.width: root.checked ? 0 : 2
        border.color: Theme.outline

        Behavior on color {
            ColorAnimation { duration: Theme.anim }
        }

        Rectangle {
            property real d: root.checked ? 24 : 16

            width: d
            height: d
            radius: d / 2
            anchors.verticalCenter: parent.verticalCenter
            x: root.checked ? parent.width - d - 4 : 8
            color: root.checked ? Theme.fgPrimary : Theme.outline

            Behavior on x {
                NumberAnimation { duration: Theme.anim; easing.type: Theme.easing }
            }
            Behavior on d {
                NumberAnimation { duration: Theme.anim; easing.type: Theme.easing }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled(!root.checked)
    }
}
