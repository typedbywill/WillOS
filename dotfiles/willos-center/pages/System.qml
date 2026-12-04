import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

Flickable {
    id: root

    property var confirm
    property string mode: "switch"

    function dateOf(ts: int): string {
        return new Date(ts * 1000).toLocaleString(Qt.locale(), "dd/MM/yyyy · HH:mm");
    }

    contentHeight: column.implicitHeight + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    ColumnLayout {
        id: column

        width: root.width
        spacing: Theme.spacing

        PageHeader {
            title: "Sistema"
            subtitle: "Rebuild, gerações e restauração. Toda geração continua disponível no boot."

            Button {
                kind: "text"
                icon: "refresh"
                text: "Atualizar"
                onClicked: {
                    Center.refreshStatus();
                    Center.refreshGenerations();
                }
            }
        }

        Card {
            Layout.fillWidth: true
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                Rectangle {
                    implicitWidth: 56
                    implicitHeight: 56
                    radius: 18
                    color: Theme.primaryContainer

                    Icon {
                        anchors.centerIn: parent
                        text: "construction"
                        size: 28
                        color: Theme.fgPrimaryContainer
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        text: "Rebuild do WillOS"
                        size: 20
                        weight: Font.Bold
                    }

                    Label {
                        Layout.fillWidth: true
                        text: Center.changes.length ? `Inclui ${Center.changes.length} mudança(s) da fila. Roda o mesmo motor do comando \`rebuild\`: sincroniza o Git, compila, ativa e faz o commit da geração.` : "Roda o mesmo motor do comando `rebuild`: sincroniza o Git, compila, ativa e faz o commit da geração."
                        muted: true
                        wrapMode: Text.WordWrap
                    }
                }
            }

            RowLayout {
                spacing: 12

                Segmented {
                    value: root.mode
                    options: [
                        { value: "switch", label: "Ativar agora", icon: "bolt" },
                        { value: "test", label: "Só testar", icon: "science" },
                        { value: "boot", label: "No próximo boot", icon: "power_settings_new" }
                    ]
                    onPicked: v => root.mode = v
                }

                Item {
                    Layout.fillWidth: true
                }

                Button {
                    text: "Rebuild"
                    icon: "rocket_launch"
                    enabled: !Center.jobRunning
                    onClicked: Center.apply(root.mode)
                }
            }

            Label {
                Layout.fillWidth: true
                text: root.mode === "test" ? "“Só testar” ativa a configuração sem criar entrada no boot: reiniciar volta à geração atual."
                    : root.mode === "boot" ? "A nova geração vira padrão no próximo boot; nada muda agora."
                    : "A nova geração é ativada imediatamente e vira o padrão do boot."
                muted: true
                size: 12
                wrapMode: Text.WordWrap
            }

            Button {
                visible: !Center.jobRunning && Center.jobResult !== null && !Center.jobVisible
                kind: "text"
                icon: "terminal"
                text: "Ver último log"
                onClicked: Center.jobVisible = true
            }
        }

        SectionTitle {
            Layout.topMargin: 8
            text: "Gerações"
            icon: "history"
        }

        Repeater {
            model: Center.generations

            delegate: Card {
                id: gen

                required property var modelData
                required property int index

                Layout.fillWidth: true
                padding: 16
                color: modelData.current ? Theme.secondaryContainer : Theme.surfaceContainer

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        implicitWidth: 52
                        implicitHeight: 52
                        radius: 26
                        color: gen.modelData.current ? Theme.primary : Theme.surfaceContainerHighest

                        Label {
                            anchors.centerIn: parent
                            text: `#${gen.modelData.number}`
                            weight: Font.Bold
                            color: gen.modelData.current ? Theme.fgPrimary : Theme.fg
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            spacing: 8

                            Label {
                                text: root.dateOf(gen.modelData.date)
                                size: 15
                                weight: Font.DemiBold
                                color: gen.modelData.current ? Theme.fgSecondaryContainer : Theme.fg
                            }

                            Chip {
                                visible: gen.modelData.current
                                text: "em uso"
                                icon: "check_circle"
                                implicitHeight: 22
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            text: `NixOS ${gen.modelData.nixosVersion} · Linux ${gen.modelData.kernel}`
                            muted: true
                            size: 12.5
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: !!gen.modelData.commit
                            text: gen.modelData.commit ? `${gen.modelData.commit.hash}  ${gen.modelData.commit.subject}` : ""
                            font.family: Theme.mono
                            size: 11.5
                            muted: true
                        }
                    }

                    Button {
                        visible: !gen.modelData.current
                        kind: "outlined"
                        text: "Restaurar"
                        icon: "settings_backup_restore"
                        enabled: !Center.jobRunning
                        onClicked: root.confirm.open(`Restaurar a geração #${gen.modelData.number}?`, "O sistema volta para essa configuração agora e ela vira o padrão do boot. O repositório Git não é alterado: o próximo rebuild aplica o estado atual do repositório de novo.", "Restaurar", true, () => Center.rollback(gen.modelData.number))
                    }
                }
            }
        }

        Label {
            visible: Center.generations.length === 0
            text: "Nenhuma geração encontrada."
            muted: true
        }
    }
}
