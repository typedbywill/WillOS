import QtQuick
import QtQuick.Layouts
import qs.services

Item {
    id: root

    property string icon
    property string label
    property bool active
    property int badge: 0
    signal clicked

    implicitWidth: 80
    implicitHeight: 64

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 4

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 56
            implicitHeight: 32
            radius: 16
            color: root.active ? Theme.secondaryContainer : mouse.containsMouse ? Theme.alpha(Theme.fg, 0.08) : "transparent"

            Behavior on color {
                ColorAnimation { duration: Theme.anim }
            }

            Icon {
                anchors.centerIn: parent
                text: root.icon
                filled: root.active
                color: root.active ? Theme.fgSecondaryContainer : Theme.fgMuted
            }

            Rectangle {
                visible: root.badge > 0
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: 6
                anchors.topMargin: -2
                implicitWidth: Math.max(16, badgeText.implicitWidth + 8)
                implicitHeight: 16
                radius: 8
                color: Theme.error

                Label {
                    id: badgeText

                    anchors.centerIn: parent
                    text: root.badge
                    size: 10
                    weight: Font.Bold
                    color: Theme.fgError
                }
            }
        }

        Label {
            Layout.alignment: Qt.AlignHCenter
            text: root.label
            size: 12
            weight: root.active ? Font.DemiBold : Font.Medium
            color: root.active ? Theme.fg : Theme.fgMuted
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
