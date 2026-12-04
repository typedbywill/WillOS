import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

Flickable {
    id: root

    signal navigate(int page)

    readonly property var st: Center.status

    function ago(usec: string): string {
        if (!usec || usec === "0" || usec === "n/a")
            return "nunca";
        return usec;
    }

    contentHeight: column.implicitHeight + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    ColumnLayout {
        id: column

        width: root.width
        spacing: Theme.spacing

        // Destaque
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: hero.implicitHeight + 56
            radius: Theme.radiusLarge
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.primaryContainer }
                GradientStop { position: 1; color: Theme.tertiaryContainer }
            }

            RowLayout {
                id: hero

                anchors.fill: parent
                anchors.margins: 28
                spacing: 24

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Label {
                        text: "Olá" + (Center.machine?.fields?.find(f => f.key === "local.fullName")?.effective ? `, ${Center.machine.fields.find(f => f.key === "local.fullName").effective.split(" ")[0]}` : "") + " 👋"
                        size: 15
                        color: Theme.fgPrimaryContainer
                        opacity: 0.85
                    }

                    Label {
                        text: root.st?.hostName ?? "WillOS"
                        size: 40
                        weight: Font.Bold
                        color: Theme.fgPrimaryContainer
                    }

                    Label {
                        text: root.st ? `NixOS ${root.st.nixosVersion} · Linux ${root.st.kernel} · Geração #${root.st.generation}` : "Carregando…"
                        color: Theme.fgPrimaryContainer
                        opacity: 0.85
                    }

                    RowLayout {
                        Layout.topMargin: 6
                        spacing: 8

                        Chip {
                            visible: root.st?.rebootPending ?? false
                            text: "Reinício pendente"
                            icon: "restart_alt"
                            tint: Theme.fgPrimaryContainer
                        }

                        Chip {
                            visible: Center.changes.length > 0
                            text: `${Center.changes.length} na fila`
                            icon: "schedule"
                            tint: Theme.fgPrimaryContainer
                        }
                    }
                }

                Icon {
                    text: "deployed_code"
                    size: 96
                    filled: true
                    color: Theme.alpha(Theme.fgPrimaryContainer, 0.25)
                }
            }
        }

        // Cartões de status
        GridLayout {
            Layout.fillWidth: true
            columns: root.width > 900 ? 4 : 2
            columnSpacing: Theme.spacing
            rowSpacing: Theme.spacing

            StatCard {
                icon: "commit"
                title: "Repositório"
                value: root.st?.git?.branch ?? "—"
                detail: {
                    const g = root.st?.git;
                    if (!g)
                        return "";
                    const parts = [];
                    if (g.ahead)
                        parts.push(`${g.ahead} a enviar`);
                    if (g.behind)
                        parts.push(`${g.behind} a receber`);
                    if (g.dirty)
                        parts.push(`${g.dirty} alterados`);
                    return parts.length ? parts.join(" · ") : `em dia · ${g.lastCommitAgo}`;
                }
                onClicked: root.navigate(1)
            }

            StatCard {
                icon: "sync"
                title: "Auto-sync"
                value: root.st?.autoSync?.timer === "active" ? "Ativo" : "Desligado"
                detail: root.st?.autoSync?.timer === "active" ? `próximo: ${root.st.autoSync.next || "—"}` : "Ative em Máquina → Serviços"
                onClicked: root.navigate(4)
            }

            StatCard {
                icon: "memory"
                title: "GPU"
                value: Center.machine?.fields?.find(f => f.key === "gpu.type")?.effective ?? "—"
                detail: "Drivers gerenciados por modules/gpu.nix"
                onClicked: root.navigate(4)
            }

            StatCard {
                icon: "inventory_2"
                title: "Pacotes extras"
                value: `${(Center.packages.system?.length ?? 0) + (Center.packages.user?.length ?? 0)}`
                detail: "instalados pelo WillOS Center"
                onClicked: root.navigate(3)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing

            // Inputs do flake
            Card {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop

                RowLayout {
                    Layout.fillWidth: true

                    SectionTitle {
                        text: "Inputs do flake"
                        icon: "account_tree"
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Button {
                        kind: "tonal"
                        text: "Atualizar todos"
                        icon: "update"
                        enabled: !Center.jobRunning
                        onClicked: Center.updateInputs([])
                    }
                }

                Repeater {
                    model: root.st?.inputs ?? []

                    delegate: RowLayout {
                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            implicitWidth: 8
                            implicitHeight: 8
                            radius: 4
                            color: modelData.ageDays > 30 ? Theme.error : modelData.ageDays > 10 ? Theme.tertiary : Theme.success
                        }

                        Label {
                            text: modelData.name
                            weight: Font.Medium
                            Layout.preferredWidth: 150
                        }

                        Label {
                            text: modelData.rev
                            font.family: Theme.mono
                            muted: true
                            size: 12
                        }

                        Label {
                            Layout.fillWidth: true
                            text: "último commit " + (modelData.ageDays === 0 ? "hoje" : modelData.ageDays === 1 ? "há 1 dia" : `há ${modelData.ageDays} dias`)
                            muted: true
                            horizontalAlignment: Text.AlignRight
                        }

                        IconButton {
                            icon: "download"
                            enabled: !Center.jobRunning
                            onClicked: Center.updateInputs([modelData.name])
                        }
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: "Depois de atualizar, aplique um rebuild (Sistema → Rebuild) para usar as novas versões."
                    muted: true
                    size: 12
                    wrapMode: Text.WordWrap
                }
            }

            // Apps empacotados localmente
            Card {
                Layout.preferredWidth: 340
                Layout.alignment: Qt.AlignTop

                SectionTitle {
                    text: "Apps locais"
                    icon: "new_releases"
                }

                Label {
                    Layout.fillWidth: true
                    text: Center.appUpdates === null ? "Verifica novas versões dos apps empacotados em pkgs/ (ex.: wacli)." : Center.appUpdates.updates.length ? "" : "Tudo atualizado ✨"
                    visible: text !== ""
                    muted: true
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: Center.appUpdates?.updates ?? []

                    delegate: RowLayout {
                        required property var modelData

                        spacing: 10

                        Icon {
                            text: "upgrade"
                            color: Theme.tertiary
                        }

                        Label {
                            text: `${modelData.app}  ${modelData.from} → ${modelData.to}`
                            weight: Font.Medium
                        }
                    }
                }

                Label {
                    visible: (Center.appUpdates?.updates?.length ?? 0) > 0
                    Layout.fillWidth: true
                    text: "Para atualizar, rode `rebuild` no terminal e escolha a opção do app."
                    muted: true
                    size: 12
                    wrapMode: Text.WordWrap
                }

                Button {
                    kind: "tonal"
                    text: "Verificar"
                    icon: "search"
                    busy: Center.checkingApps
                    onClicked: Center.checkAppUpdates()
                }
            }
        }
    }

    component StatCard: Card {
        id: card

        property string icon
        property string title
        property string value
        property string detail

        Layout.fillWidth: true
        Layout.preferredHeight: 150
        spacing: 6
        clickable: true
        color: hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainer

        RowLayout {
            spacing: 10

            Icon {
                text: card.icon
                color: Theme.primary
            }

            Label {
                text: card.title
                muted: true
                weight: Font.Medium
            }
        }

        Item {
            Layout.fillHeight: true
        }

        Label {
            Layout.fillWidth: true
            text: card.value
            size: 24
            weight: Font.Bold
        }

        Label {
            Layout.fillWidth: true
            text: card.detail
            muted: true
            size: 12
        }
    }
}
