import QtQuick
import QtQuick.Layouts
import qs.services

// Linha de configuração: título, descrição, controle à direita.
// Mostra se o valor vem do WillOS Center (override) ou se está pendente.
RowLayout {
    id: root

    property string title
    property string description
    property string icon
    property var field: null // entrada de Center.machine.fields
    default property alias control: slot.data

    readonly property bool pending: field !== null && JSON.stringify(field.desired) !== JSON.stringify(field.override)
    readonly property bool overridden: field !== null && field.desired !== null && field.desired !== undefined

    spacing: 16
    Layout.fillWidth: true
    Layout.minimumHeight: 52

    Rectangle {
        visible: root.icon !== ""
        implicitWidth: 40
        implicitHeight: 40
        radius: 12
        color: Theme.alpha(Theme.primary, 0.12)

        Icon {
            anchors.centerIn: parent
            text: root.icon
            color: Theme.primary
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Label {
                text: root.title
                size: 15
                weight: Font.Medium
            }

            Chip {
                visible: root.pending
                text: "pendente"
                icon: "schedule"
                tint: Theme.tertiary
                implicitHeight: 22
            }

            Item {
                Layout.fillWidth: true
            }
        }

        Label {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.description
            muted: true
            size: 12.5
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
    }

    IconButton {
        visible: root.overridden
        icon: "restart_alt"
        tooltip: "Voltar ao valor do local-config.nix"
        onClicked: Center.setField(root.field.key, null)
    }

    Item {
        id: slot

        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
    }
}
