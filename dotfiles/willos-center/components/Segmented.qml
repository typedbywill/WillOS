import QtQuick
import QtQuick.Layouts
import qs.services

// Botões segmentados: options = [{ value, label, icon? }]
Rectangle {
    id: root

    property var options: []
    property var value
    signal picked(var value)

    implicitHeight: 40
    implicitWidth: row.implicitWidth
    radius: height / 2
    color: "transparent"
    border.width: 1
    border.color: Theme.outlineVariant

    RowLayout {
        id: row

        anchors.fill: parent
        spacing: 0

        Repeater {
            model: root.options

            delegate: Rectangle {
                id: seg

                required property var modelData
                required property int index
                readonly property bool active: modelData.value === root.value

                Layout.fillHeight: true
                implicitWidth: segRow.implicitWidth + 28
                radius: root.radius
                color: active ? Theme.secondaryContainer : segMouse.containsMouse ? Theme.alpha(Theme.fg, 0.06) : "transparent"

                Behavior on color {
                    ColorAnimation { duration: Theme.anim }
                }

                RowLayout {
                    id: segRow

                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        visible: seg.active || !!seg.modelData.icon
                        text: seg.active ? "check" : (seg.modelData.icon ?? "")
                        size: 18
                        color: seg.active ? Theme.fgSecondaryContainer : Theme.fg
                    }

                    Label {
                        text: seg.modelData.label
                        weight: Font.Medium
                        color: seg.active ? Theme.fgSecondaryContainer : Theme.fg
                    }
                }

                MouseArea {
                    id: segMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(seg.modelData.value)
                }
            }
        }
    }
}
