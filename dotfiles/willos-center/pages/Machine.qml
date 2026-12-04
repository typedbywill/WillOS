import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

Flickable {
    id: root

    readonly property var fields: Center.machine?.fields ?? []

    function f(key: string): var {
        return fields.find(x => x.key === key) ?? null;
    }

    function val(key: string): var {
        const x = f(key);
        if (!x)
            return null;
        return x.desired !== null && x.desired !== undefined ? x.desired : x.effective;
    }

    contentHeight: column.implicitHeight + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: Center.loadTimezones()

    ColumnLayout {
        id: column

        width: root.width
        spacing: Theme.spacing

        PageHeader {
            title: "Máquina"
            subtitle: Center.machine ? `${Center.machine.hostName} · ${Center.machine.username}. Valores deste computador, salvos fora do Git; vencem o local-config.nix.` : "Lendo a configuração efetiva do flake…"

            Button {
                kind: "text"
                icon: "refresh"
                text: "Reavaliar"
                busy: Center.loadingMachine
                onClicked: Center.refreshMachine(true)
            }
        }

        Rectangle {
            visible: !!Center.machine?.evalError
            Layout.fillWidth: true
            implicitHeight: errText.implicitHeight + 24
            radius: Theme.radiusSmall
            color: Theme.errorContainer

            Label {
                id: errText

                anchors.fill: parent
                anchors.margins: 12
                text: `Não foi possível avaliar o flake: ${Center.machine?.evalError ?? ""}`
                color: Theme.fgErrorContainer
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
        }

        // Identidade
        SectionTitle {
            text: "Identidade"
            icon: "badge"
        }

        Card {
            Layout.fillWidth: true

            SettingRow {
                icon: "person"
                title: "Nome completo"
                description: "Nome de exibição da conta."
                field: root.f("local.fullName")

                Field {
                    initial: root.val("local.fullName") ?? ""
                    onCommitted: v => Center.setField("local.fullName", v)
                }
            }

            SettingRow {
                icon: "commit"
                title: "Autor Git"
                description: "Usado nos commits deste computador (inclusive os do rebuild)."
                field: root.f("local.gitName")

                Field {
                    initial: root.val("local.gitName") ?? ""
                    onCommitted: v => Center.setField("local.gitName", v)
                }
            }

            SettingRow {
                icon: "alternate_email"
                title: "E-mail Git"
                field: root.f("local.gitEmail")

                Field {
                    initial: root.val("local.gitEmail") ?? ""
                    onCommitted: v => Center.setField("local.gitEmail", v)
                }
            }
        }

        // Região
        SectionTitle {
            text: "Região e teclado"
            icon: "language"
        }

        Card {
            Layout.fillWidth: true

            SettingRow {
                icon: "schedule"
                title: "Fuso horário"
                description: "Digite para filtrar (ex.: Sao_Paulo, Lisbon)."
                field: root.f("local.timeZone")

                ColumnLayout {
                    spacing: 4

                    Field {
                        id: tzField

                        initial: root.val("local.timeZone") ?? ""
                        icon: "public"
                        onCommitted: v => {
                            if (Center.timezones.indexOf(v) >= 0)
                                Center.setField("local.timeZone", v);
                        }
                    }

                    Rectangle {
                        id: tzPopup

                        readonly property var matches: {
                            const q = tzField.text.toLowerCase();
                            if (q.length < 2 || q === (tzField.initial ?? "").toLowerCase())
                                return [];
                            return Center.timezones.filter(z => z.toLowerCase().includes(q)).slice(0, 6);
                        }

                        visible: matches.length > 0
                        Layout.preferredWidth: tzField.width
                        implicitHeight: tzList.implicitHeight + 8
                        radius: Theme.radiusSmall
                        color: Theme.surfaceContainerHighest

                        Column {
                            id: tzList

                            anchors.fill: parent
                            anchors.margins: 4

                            Repeater {
                                model: tzPopup.matches

                                delegate: Rectangle {
                                    required property string modelData

                                    width: tzList.width
                                    height: 32
                                    radius: 8
                                    color: tzMouse.containsMouse ? Theme.alpha(Theme.primary, 0.14) : "transparent"

                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 10
                                        text: modelData
                                    }

                                    MouseArea {
                                        id: tzMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            tzField.text = modelData;
                                            Center.setField("local.timeZone", modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            SettingRow {
                icon: "translate"
                title: "Locale"
                description: "Idioma e formatos (ex.: pt_BR.UTF-8)."
                field: root.f("local.locale")

                Field {
                    initial: root.val("local.locale") ?? ""
                    onCommitted: v => Center.setField("local.locale", v)
                }
            }

            SettingRow {
                icon: "keyboard"
                title: "Layout do teclado"
                description: "Layout XKB do sistema e do Hyprland (ex.: br, us)."
                field: root.f("local.xkbLayout")

                Field {
                    initial: root.val("local.xkbLayout") ?? ""
                    onCommitted: v => Center.setField("local.xkbLayout", v)
                }
            }

            SettingRow {
                icon: "terminal"
                title: "Teclado do console"
                description: "Mapa dos TTYs (ex.: br-abnt2, us)."
                field: root.f("local.consoleKeyMap")

                Field {
                    initial: root.val("local.consoleKeyMap") ?? ""
                    onCommitted: v => Center.setField("local.consoleKeyMap", v)
                }
            }
        }

        // Hardware
        SectionTitle {
            text: "Hardware"
            icon: "developer_board"
        }

        Card {
            Layout.fillWidth: true

            SettingRow {
                icon: "memory"
                title: "GPU"
                description: "Define drivers, aceleração e AQ_DRM_DEVICES via modules/gpu.nix."
                field: root.f("gpu.type")

                Segmented {
                    value: root.val("gpu.type")
                    options: [
                        { value: "intel", label: "Intel" },
                        { value: "amd", label: "AMD" },
                        { value: "nvidia", label: "NVIDIA" },
                        { value: "hybrid-intel-nvidia", label: "Híbrida" },
                        { value: "none", label: "Nenhuma" }
                    ]
                    onPicked: v => Center.setField("gpu.type", v)
                }
            }

            SettingRow {
                icon: "desktop_windows"
                title: "Monitores"
                description: "Resolução, taxa e posição. Salvo em ~/.config/hypr/monitors.conf, sem rebuild."

                Button {
                    kind: "tonal"
                    text: "Abrir"
                    icon: "open_in_new"
                    onClicked: Quickshell.execDetached(["nwg-displays"])
                }
            }
        }

        // Serviços
        SectionTitle {
            text: "Serviços"
            icon: "settings_suggest"
        }

        Card {
            Layout.fillWidth: true

            SettingRow {
                icon: "cast"
                title: "Sunshine"
                description: "Servidor de game streaming e acesso remoto (Moonlight)."
                field: root.f("sunshine.enable")

                Toggle {
                    checked: root.val("sunshine.enable") === true
                    onToggled: v => Center.setField("sunshine.enable", v)
                }
            }

            SettingRow {
                icon: "sync"
                title: "Auto-sync"
                description: "Busca o repositório remoto periodicamente e aplica o rebuild sozinho."
                field: root.f("autoSync.enable")

                Toggle {
                    checked: root.val("autoSync.enable") === true
                    onToggled: v => Center.setField("autoSync.enable", v)
                }
            }

            ColumnLayout {
                visible: root.val("autoSync.enable") === true
                Layout.fillWidth: true
                Layout.leftMargin: 56
                spacing: 8

                SettingRow {
                    title: "Intervalo"
                    description: "Formato systemd (ex.: 15min, 1h)."
                    field: root.f("autoSync.interval")

                    Field {
                        implicitWidth: 160
                        initial: root.val("autoSync.interval") ?? ""
                        onCommitted: v => Center.setField("autoSync.interval", v)
                    }
                }

                SettingRow {
                    title: "Branch"
                    field: root.f("autoSync.branch")

                    Field {
                        implicitWidth: 160
                        initial: root.val("autoSync.branch") ?? ""
                        onCommitted: v => Center.setField("autoSync.branch", v)
                    }
                }

                SettingRow {
                    title: "Ação"
                    description: "“Imediata” ativa na hora; “No boot” espera reiniciar."
                    field: root.f("autoSync.action")

                    Segmented {
                        value: root.val("autoSync.action")
                        options: [
                            { value: "switch", label: "Imediata" },
                            { value: "boot", label: "No boot" }
                        ]
                        onPicked: v => Center.setField("autoSync.action", v)
                    }
                }
            }
        }

        Item {
            implicitHeight: 90 // espaço para a barra de pendências
        }
    }
}
