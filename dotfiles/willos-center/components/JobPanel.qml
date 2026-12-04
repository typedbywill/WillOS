import QtQuick
import QtQuick.Layouts
import qs.services

// Painel de execução: rebuild, rollback ou update de inputs com log ao vivo.
Rectangle {
    id: root

    property var confirm // ConfirmDialog
    property real now: Date.now()
    readonly property bool done: !Center.jobRunning && Center.jobResult !== null
    readonly property bool ok: done && Center.jobResult.ok
    readonly property int elapsed: Math.max(0, Math.floor(((Center.jobRunning ? now : (endedAt || now)) - Center.jobStarted) / 1000))
    property real endedAt: 0

    function two(n: int): string {
        return n < 10 ? `0${n}` : `${n}`;
    }

    color: Theme.surfaceContainerLow
    radius: Theme.radiusLarge
    opacity: Center.jobVisible ? 1 : 0
    visible: opacity > 0
    scale: Center.jobVisible ? 1 : 0.97

    Behavior on opacity {
        NumberAnimation { duration: Theme.anim }
    }
    Behavior on scale {
        NumberAnimation { duration: Theme.anim; easing.type: Theme.easing }
    }

    Connections {
        target: Center

        function onJobRunningChanged(): void {
            root.endedAt = Center.jobRunning ? 0 : Date.now();
        }
    }

    Timer {
        running: Center.jobRunning
        interval: 1000
        repeat: true
        onTriggered: root.now = Date.now()
    }

    MouseArea {
        anchors.fill: parent
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 28
        spacing: 18

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            Rectangle {
                implicitWidth: 52
                implicitHeight: 52
                radius: 26
                color: root.done ? (root.ok ? Theme.alpha(Theme.success, 0.18) : Theme.errorContainer) : Theme.primaryContainer

                Icon {
                    id: jobIcon

                    anchors.centerIn: parent
                    text: root.done ? (root.ok ? "check" : "error") : "progress_activity"
                    size: 28
                    color: root.done ? (root.ok ? Theme.success : Theme.fgErrorContainer) : Theme.fgPrimaryContainer

                    RotationAnimation on rotation {
                        running: Center.jobRunning
                        from: 0
                        to: 360
                        duration: 1100
                        loops: Animation.Infinite
                        // Ao parar, volta o ícone (check/erro) para a posição normal.
                        onRunningChanged: if (!running) jobIcon.rotation = 0
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Label {
                    text: Center.jobTitle
                    size: 24
                    weight: Font.Bold
                }

                Label {
                    Layout.fillWidth: true
                    muted: true
                    text: {
                        const t = `${root.two(Math.floor(root.elapsed / 60))}:${root.two(root.elapsed % 60)}`;
                        if (!root.done)
                            return `${Center.jobPhase} · ${t}`;
                        if (root.ok)
                            return Center.jobResult.generation ? `Concluído em ${t} · geração #${Center.jobResult.generation} ativa` : Center.jobResult.message ? `Concluído em ${t} · ${Center.jobResult.message}` : `Concluído em ${t}`;
                        return Center.jobResult.message ?? `Falhou após ${t} (código ${Center.jobResult.code})`;
                    }
                }
            }

            Button {
                visible: Center.jobRunning
                kind: "danger"
                text: "Cancelar"
                icon: "stop"
                onClicked: root.confirm.open("Cancelar a execução?", "Interromper durante a ativação pode deixar serviços num estado intermediário. Se a compilação ainda não terminou, é seguro.", "Interromper", true, () => Center.cancelJob())
            }

            Button {
                visible: !Center.jobRunning
                text: "Fechar"
                kind: root.ok ? "filled" : "tonal"
                onClicked: Center.jobVisible = false
            }
        }

        // Linha do tempo das fases
        Flickable {
            Layout.fillWidth: true
            implicitHeight: 34
            contentWidth: phaseRow.implicitWidth
            clip: true
            visible: Center.jobPhases.count > 0
            onContentWidthChanged: contentX = Math.max(0, contentWidth - width)

            Row {
                id: phaseRow

                spacing: 8

                Repeater {
                    model: Center.jobPhases

                    delegate: Chip {
                        required property string title
                        required property int index

                        readonly property bool last: index === Center.jobPhases.count - 1

                        text: title
                        icon: last && Center.jobRunning ? "pending" : (last && root.done && !root.ok ? "close" : "check")
                        tint: last && root.done && !root.ok ? Theme.error : last && Center.jobRunning ? Theme.primary : Theme.success
                        implicitHeight: 30
                    }
                }
            }
        }

        // Log
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radius
            color: Theme.surfaceContainerLowest

            ListView {
                id: log

                property bool follow: true

                anchors.fill: parent
                anchors.margins: 16
                clip: true
                model: Center.jobLog
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds
                onCountChanged: if (follow) positionViewAtEnd()
                onMovementEnded: follow = atYEnd

                delegate: Text {
                    required property string line
                    required property string kind

                    width: log.width
                    text: line
                    wrapMode: Text.WrapAnywhere
                    font.family: kind === "phase" ? Theme.font : Theme.mono
                    font.pixelSize: kind === "phase" ? 14 : 12
                    font.weight: kind === "phase" ? Font.DemiBold : Font.Normal
                    topPadding: kind === "phase" ? 10 : 0
                    color: kind === "phase" ? Theme.primary
                        : /(✖|error|falhou|failed)/i.test(line) ? Theme.error
                        : /(✔|warning|aviso)/i.test(line) ? Theme.tertiary
                        : Theme.fgMuted
                }
            }

            IconButton {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 12
                visible: !log.follow
                icon: "vertical_align_bottom"
                tint: Theme.primary
                onClicked: {
                    log.follow = true;
                    log.positionViewAtEnd();
                }
            }
        }
    }
}
