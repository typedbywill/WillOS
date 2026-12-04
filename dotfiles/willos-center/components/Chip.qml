import QtQuick
import QtQuick.Layouts
import qs.services

Rectangle {
    id: root

    property string text
    property string icon
    property color tint: Theme.primary

    implicitHeight: 26
    implicitWidth: row.implicitWidth + 20
    radius: height / 2
    color: Theme.alpha(tint, 0.14)

    RowLayout {
        id: row

        anchors.centerIn: parent
        spacing: 4

        Icon {
            visible: root.icon !== ""
            text: root.icon
            size: 15
            color: root.tint
        }

        Label {
            text: root.text
            size: 12
            weight: Font.Medium
            color: root.tint
        }
    }
}
