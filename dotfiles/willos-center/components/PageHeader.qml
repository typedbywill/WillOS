import QtQuick
import QtQuick.Layouts
import qs.services

RowLayout {
    id: root

    property string title
    property string subtitle
    default property alias actions: actionRow.data

    Layout.fillWidth: true
    spacing: 16

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Label {
            text: root.title
            size: 30
            weight: Font.Bold
        }

        Label {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.subtitle
            muted: true
            size: 14
        }
    }

    RowLayout {
        id: actionRow

        spacing: 8
    }
}
