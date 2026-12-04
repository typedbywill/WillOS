import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell.Widgets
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

    // Relógio do destaque (atualiza a cada 10 s; sobra precisão de minuto).
    QtObject {
        id: clock

        property string text: ""

        function refresh(): void {
            const now = new Date();
            const day = now.toLocaleDateString(Qt.locale("pt_BR"), "dddd, d 'de' MMMM");
            text = `${day.charAt(0).toUpperCase()}${day.slice(1)} · ${now.toLocaleTimeString(Qt.locale("pt_BR"), "HH:mm")}`;
        }

        Component.onCompleted: refresh()
    }

    Timer {
        interval: 10000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: clock.refresh()
    }
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    ColumnLayout {
        id: column

        width: root.width
        spacing: Theme.spacing

        // Destaque: fundo vivo (orbes + formas flutuando) e a logo animada.
        ClippingRectangle {
            id: heroBox

            Layout.fillWidth: true
            implicitHeight: Math.max(260, hero.implicitHeight + 64)
            radius: Theme.radiusLarge
            color: "transparent"

            // Fase comum das animações lentas do fundo (uma volta a cada ~40 s).
            property real drift: 0

            NumberAnimation on drift {
                running: root.visible
                from: 0
                to: Math.PI * 2
                duration: 40000
                loops: Animation.Infinite
            }

            Rectangle {
                anchors.fill: parent
                // O tertiaryContainer de alguns esquemas é claro demais para o
                // texto onPrimaryContainer; só tinge o fim do gradiente com ele.
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.primaryContainer }
                    GradientStop { position: 0.55; color: Qt.tint(Theme.primaryContainer, Theme.alpha(Theme.tertiaryContainer, 0.12)) }
                    GradientStop { position: 1; color: Qt.tint(Theme.surfaceContainerHigh, Theme.alpha(Theme.tertiaryContainer, Theme.light ? 0.5 : 0.22)) }
                }
            }

            GlowOrb {
                size: heroBox.height * 1.6
                colour: Theme.primary
                strength: Theme.light ? 0.35 : 0.22
                x: heroBox.width * 0.12 + Math.cos(heroBox.drift) * heroBox.width * 0.12 - size / 2
                y: heroBox.height * 0.2 + Math.sin(heroBox.drift * 2) * heroBox.height * 0.25 - size / 2
            }

            GlowOrb {
                size: heroBox.height * 1.4
                colour: Theme.tertiary
                strength: Theme.light ? 0.3 : 0.2
                x: heroBox.width * 0.55 + Math.sin(heroBox.drift) * heroBox.width * 0.15 - size / 2
                y: heroBox.height * 0.95 + Math.cos(heroBox.drift * 3) * heroBox.height * 0.2 - size / 2
            }

            DriftingShapes {
                anchors.fill: parent
                running: root.visible
            }

            RowLayout {
                id: hero

                anchors.fill: parent
                anchors.margins: 32
                anchors.rightMargin: 20
                spacing: 24

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Label {
                        Layout.fillWidth: true
                        text: {
                            const name = Center.machine?.fields?.find(f => f.key === "local.fullName")?.effective;
                            return "Olá" + (name ? `, ${name.split(" ")[0]}` : "") + " 👋";
                        }
                        size: 15
                        color: Theme.fgPrimaryContainer
                        opacity: 0.85
                    }

                    Label {
                        Layout.fillWidth: true
                        text: root.st?.hostName ?? "WillOS"
                        size: 44
                        weight: Font.Bold
                        color: Theme.fgPrimaryContainer
                        elide: Text.ElideRight
                    }

                    Label {
                        Layout.fillWidth: true
                        text: root.st ? `NixOS ${root.st.nixosVersion} · Linux ${root.st.kernel} · Geração #${root.st.generation}` : "Carregando…"
                        color: Theme.fgPrimaryContainer
                        opacity: 0.85
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.topMargin: 10
                        spacing: 8

                        Chip {
                            text: clock.text
                            icon: "schedule"
                            tint: Theme.fgPrimaryContainer
                        }

                        Chip {
                            visible: root.st?.rebootPending ?? false
                            text: "Reinício pendente"
                            icon: "restart_alt"
                            tint: Theme.fgPrimaryContainer
                        }

                        Chip {
                            visible: Center.changes.length > 0
                            text: `${Center.changes.length} na fila`
                            icon: "pending_actions"
                            tint: Theme.fgPrimaryContainer
                        }
                    }
                }

                // Logo viva: o arco gira com as cores do tema, a logo flutua e
                // "respira"; no hover o cometa acelera.
                Item {
                    id: logoBox

                    Layout.preferredWidth: 260
                    Layout.preferredHeight: 196
                    Layout.alignment: Qt.AlignVCenter
                    visible: heroBox.width > 760

                    readonly property real breath: (Math.sin(heroBox.drift * 12) + 1) / 2

                    GlowOrb {
                        anchors.centerIn: parent
                        size: parent.width * (1.05 + logoBox.breath * 0.15)
                        colour: Theme.primary
                        strength: 0.14 + logoBox.breath * 0.1
                    }

                    WillosLogo {
                        id: bigLogo

                        anchors.fill: parent
                        transform: Translate {
                            y: Math.sin(heroBox.drift * 8) * 5
                        }
                        animated: root.visible
                        speed: logoHover.hovered ? 3.2 : 1
                        ringColour: Theme.primary
                        accentColour: Theme.tertiary
                        cometColour: Theme.light ? Theme.tertiary : Qt.lighter(Theme.tertiary, 1.2)
                        wingColour: Theme.fg

                        layer.enabled: true
                        layer.samples: 4
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Theme.primary
                            shadowBlur: 1
                            shadowOpacity: 0.45 + logoBox.breath * 0.3
                            shadowHorizontalOffset: 0
                            shadowVerticalOffset: 0
                            blurMax: 48
                        }

                        HoverHandler {
                            id: logoHover
                        }
                    }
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

    // Luz difusa redonda (gradiente radial até transparente; sem blur real).
    component GlowOrb: Shape {
        id: orb

        property real size: 200
        property color colour: Theme.primary
        property real strength: 0.25

        width: size
        height: size
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: orb.size / 2
                centerY: orb.size / 2
                centerRadius: orb.size / 2
                focalX: centerX
                focalY: centerY

                GradientStop { position: 0; color: Theme.alpha(orb.colour, orb.strength) }
                GradientStop { position: 0.45; color: Theme.alpha(orb.colour, orb.strength * 0.4) }
                GradientStop { position: 1; color: Theme.alpha(orb.colour, 0) }
            }

            PathAngleArc {
                centerX: orb.size / 2
                centerY: orb.size / 2
                radiusX: orb.size / 2
                radiusY: orb.size / 2
                sweepAngle: 360
            }
        }
    }
}
