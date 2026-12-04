import QtQuick
import qs.services

Text {
    property real size: 14
    property bool muted: false
    property int weight: Font.Normal

    font.family: Theme.font
    font.pixelSize: size
    font.weight: weight
    color: muted ? Theme.fgMuted : Theme.fg
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
