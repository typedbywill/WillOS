import QtQuick
import QtQuick.Layouts
import qs.services

// Superfície arredondada com conteúdo em coluna.
Rectangle {
    id: root

    default property alias content: column.data
    property real padding: 20
    property alias spacing: column.spacing
    property bool clickable: false
    readonly property bool hovered: hover.containsMouse
    signal clicked

    radius: Theme.radius
    color: Theme.surfaceContainer
    implicitHeight: column.implicitHeight + padding * 2
    implicitWidth: column.implicitWidth + padding * 2

    Behavior on color {
        ColorAnimation { duration: Theme.anim }
    }

    MouseArea {
        id: hover

        anchors.fill: parent
        z: 10
        enabled: root.clickable
        hoverEnabled: root.clickable
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    ColumnLayout {
        id: column

        anchors.fill: parent
        anchors.margins: root.padding
        spacing: 12
    }
}
