import QtQuick
import qs.services

// Ícone Material Symbols (mesma fonte do Caelestia).
Text {
    property real size: 22
    property bool filled: false

    font.family: Theme.icons
    font.pixelSize: size
    font.variableAxes: ({ FILL: filled ? 1 : 0, opsz: size })
    color: Theme.fg
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
