import QtQuick
import QtQuick.Layouts
import qs.services

// Barra flutuante com a fila de mudanças e o botão Aplicar.
Rectangle {
    id: root

    property bool expanded: false
    property string mode: "switch"
    readonly property int count: Center.changes.length
    readonly property bool shown: count > 0 && !Center.jobVisible

    function fmt(v: var): string {
        if (v === null || v === undefined || v === "")
            return "padrão";
        if (v === true)
            return "ativado";
        if (v === false)
            return "desativado";
        return String(v);
    }

    function effectiveOf(key: string): var {
        const f = (Center.machine?.fields ?? []).find(x => x.key === key);
        return f ? f.effective : null;
    }

    radius: Theme.radiusLarge
    color: Theme.surfaceContainerHighest
    border.width: 1
    border.color: Theme.alpha(Theme.primary, 0.35)
    implicitHeight: column.implicitHeight + 24
    opacity: shown ? 1 : 0
    visible: opacity > 0
    transform: Translate {
        y: root.shown ? 0 : 40

        Behavior on y {
            NumberAnimation { duration: Theme.anim; easing.type: Theme.easing }
        }
    }

    Behavior on opacity {
        NumberAnimation { duration: Theme.anim }
    }

    onShownChanged: if (!shown) expanded = false

    ColumnLayout {
        id: column

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        anchors.leftMargin: 20
        spacing: 12

        ColumnLayout {
            visible: root.expanded
            Layout.fillWidth: true
            Layout.topMargin: 6
            spacing: 6

            Label {
                text: "Mudanças na fila"
                size: 13
                weight: Font.DemiBold
                color: Theme.primary
            }

            Repeater {
                model: Center.changes

                delegate: RowLayout {
                    required property var modelData

                    Layout.fillWidth: true
                    spacing: 10

                    Icon {
                        text: modelData.op === "add" ? "add_circle" : modelData.op === "remove" ? "remove_circle" : "edit"
                        size: 18
                        color: modelData.op === "remove" ? Theme.error : Theme.tertiary
                    }

                    Label {
                        text: modelData.label
                        weight: Font.Medium
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: !modelData.op
                        text: `${root.fmt(modelData.old ?? root.effectiveOf(modelData.key))}  →  ${(modelData.new === null ? "padrão do local-config" : root.fmt(modelData.new))}`
                        muted: true
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: !!modelData.op
                        text: modelData.scope === "system" ? "sistema" : "usuário"
                        muted: true
                    }
                }
            }

            RowLayout {
                Layout.topMargin: 6
                spacing: 12

                Label {
                    text: "Modo"
                    muted: true
                }

                Segmented {
                    value: root.mode
                    options: [
                        { value: "switch", label: "Aplicar agora" },
                        { value: "test", label: "Só testar" },
                        { value: "boot", label: "No próximo boot" }
                    ]
                    onPicked: v => root.mode = v
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                implicitWidth: 36
                implicitHeight: 36
                radius: 18
                color: Theme.primaryContainer

                Label {
                    anchors.centerIn: parent
                    text: root.count
                    weight: Font.Bold
                    color: Theme.fgPrimaryContainer
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Label {
                    Layout.fillWidth: true
                    text: root.count === 1 ? "1 mudança pendente" : `${root.count} mudanças pendentes`
                    size: 15
                    weight: Font.DemiBold
                }

                Label {
                    Layout.fillWidth: true
                    text: Center.changes.some(c => c.where === "global")
                        ? "Inclui mudanças Global: ao aplicar, o rebuild envia o apps.json para todas as máquinas WillOS."
                        : "Gravadas só neste computador (willos-center.json). O sistema muda ao aplicar."
                    muted: true
                    size: 12
                }
            }

            Button {
                kind: "text"
                text: root.expanded ? "Ocultar" : "Ver detalhes"
                icon: root.expanded ? "expand_more" : "expand_less"
                onClicked: root.expanded = !root.expanded
            }

            Button {
                kind: "text"
                text: "Descartar"
                onClicked: Center.discardChanges()
            }

            Button {
                text: root.mode === "test" ? "Testar" : root.mode === "boot" ? "Agendar" : "Aplicar"
                icon: "rocket_launch"
                onClicked: Center.apply(root.mode)
            }
        }
    }
}
