import QtQuick
import qs.components
import qs.services

// Uma tecla do teclado virtual. Responde a toque e mouse; vários dedos podem
// apertar teclas diferentes ao mesmo tempo (cada tecla tem o seu TapHandler).
Rectangle {
    id: root

    property real unit: 44
    property real gap: 5
    property real units: 1
    property string label
    property string icon
    property string tone: "normal"   // normal | mod | primary
    property bool active: false      // modificador ligado (Shift, Ctrl, ...)
    property bool locked: false      // Shift travado

    signal down
    signal up

    readonly property color fgColor: active || tone === "primary" ? Theme.fgPrimary
        : tone === "mod" ? Theme.fgSecondaryContainer
        : Theme.fg

    implicitWidth: units * (unit + gap) - gap
    implicitHeight: unit
    radius: unit * 0.26
    color: active || tone === "primary" ? Theme.primary
        : tone === "mod" ? Theme.secondaryContainer
        : Theme.surfaceContainerHighest

    Behavior on color {
        ColorAnimation { duration: 120 }
    }

    // Realce do toque.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: root.fgColor
        opacity: tap.pressed ? 0.22 : 0

        Behavior on opacity {
            NumberAnimation { duration: 90 }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.icon === ""
        text: root.label
        color: root.fgColor
        font.family: Theme.font
        font.pixelSize: root.unit * (root.label.length > 2 ? 0.34 : 0.46)
        font.weight: Font.Medium
    }

    Icon {
        anchors.centerIn: parent
        visible: root.icon !== ""
        text: root.icon
        size: root.unit * 0.5
        color: root.fgColor
        filled: root.locked
    }

    // Marca de "travado" (Shift duas vezes).
    Rectangle {
        visible: root.locked
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.unit * 0.1
        width: root.unit * 0.3
        height: 3
        radius: 2
        color: root.fgColor
    }

    TapHandler {
        id: tap

        gesturePolicy: TapHandler.WithinBounds
        onPressedChanged: {
            if (pressed)
                root.down();
            else
                root.up();
        }
    }
}
