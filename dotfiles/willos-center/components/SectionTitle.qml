import QtQuick
import QtQuick.Layouts
import qs.services

RowLayout {
    property string text
    property string icon

    spacing: 10
    Layout.topMargin: 4

    Icon {
        text: parent.icon
        color: Theme.primary
        size: 20
        visible: parent.icon !== ""
    }

    Label {
        text: parent.text
        size: 13
        weight: Font.DemiBold
        color: Theme.primary
        font.letterSpacing: 0.6
        font.capitalization: Font.AllUppercase
    }
}
