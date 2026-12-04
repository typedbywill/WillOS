import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

Item {
    id: root

    property string scope: "user"
    property string query
    property var results: []
    property int total: 0
    property bool searching: false
    property int searchId: 0

    readonly property var installed: {
        const set = {};
        for (const s of ["system", "user"])
            for (const p of (Center.packages[s] ?? []))
                set[p.name] = s;
        return set;
    }

    function search(): void {
        const q = query.trim();
        const id = ++searchId;
        if (q.length < 2) {
            results = [];
            total = 0;
            searching = false;
            return;
        }
        searching = true;
        Center.call(["pkg", "search", q], d => {
            if (id !== root.searchId)
                return; // resposta de uma busca antiga
            searching = false;
            results = d?.results ?? [];
            total = d?.total ?? 0;
        });
    }

    Timer {
        id: debounce

        interval: 450
        onTriggered: root.search()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing

        PageHeader {
            title: "Pacotes"
            subtitle: "Pacotes extras (ferramentas de terminal, libs) só deste computador. Para apps com interface, Flathub e flakes, use Aplicativos."
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Theme.spacing

            // Busca
            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Field {
                        id: searchField

                        Layout.fillWidth: true
                        icon: "search"
                        placeholder: "Buscar no nixpkgs (ex.: obs-studio, gimp, btop)"
                        onTextChanged: {
                            root.query = text;
                            debounce.restart();
                        }
                        Component.onCompleted: focusInput()
                    }

                    Segmented {
                        value: root.scope
                        options: [
                            { value: "user", label: "Usuário", icon: "person" },
                            { value: "system", label: "Sistema", icon: "dns" }
                        ]
                        onPicked: v => root.scope = v
                    }
                }

                Label {
                    Layout.fillWidth: true
                    muted: true
                    size: 12
                    text: root.searching ? "Buscando… a primeira busca avalia o nixpkgs inteiro e pode levar ~30 s; as seguintes são instantâneas."
                        : root.query.trim().length < 2 ? "“Usuário” instala só para a sua conta (home-manager); “Sistema” fica disponível para todas as contas."
                        : root.total > root.results.length ? `${root.total} resultados, mostrando os ${root.results.length} mais relevantes`
                        : `${root.total} resultado(s)`
                    wrapMode: Text.WordWrap
                }

                ListView {
                    id: list

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    model: root.results
                    boundsBehavior: Flickable.StopAtBounds
                    opacity: root.searching ? 0.5 : 1

                    delegate: Rectangle {
                        id: row

                        required property var modelData
                        readonly property string where: root.installed[modelData.attr] ?? ""

                        width: list.width
                        implicitHeight: rowLayout.implicitHeight + 20
                        radius: Theme.radiusSmall
                        color: rowMouse.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                        MouseArea {
                            id: rowMouse

                            anchors.fill: parent
                            hoverEnabled: true
                        }

                        RowLayout {
                            id: rowLayout

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 12

                            Rectangle {
                                implicitWidth: 40
                                implicitHeight: 40
                                radius: 12
                                color: Theme.alpha(Theme.primary, 0.12)

                                Label {
                                    anchors.centerIn: parent
                                    text: row.modelData.pname.charAt(0).toUpperCase()
                                    size: 18
                                    weight: Font.Bold
                                    color: Theme.primary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    spacing: 8

                                    Label {
                                        text: row.modelData.attr
                                        weight: Font.DemiBold
                                        size: 15
                                    }

                                    Label {
                                        text: row.modelData.version
                                        muted: true
                                        size: 12
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: row.modelData.description || "Sem descrição"
                                    muted: true
                                    size: 12.5
                                }
                            }

                            Chip {
                                visible: row.where !== ""
                                text: row.where === "system" ? "no sistema" : "no usuário"
                                icon: "check"
                                tint: Theme.success
                            }

                            Button {
                                visible: row.where === ""
                                kind: "tonal"
                                text: "Adicionar"
                                icon: "add"
                                onClicked: Center.addPackage(row.modelData.attr, root.scope)
                            }
                        }
                    }
                }
            }

            // Instalados via Center
            Card {
                Layout.preferredWidth: 340
                Layout.fillHeight: true
                spacing: 10

                SectionTitle {
                    text: "Instalados pelo Center"
                    icon: "inventory_2"
                }

                Repeater {
                    model: [
                        { scope: "user", title: "Usuário" },
                        { scope: "system", title: "Sistema" }
                    ]

                    delegate: ColumnLayout {
                        id: group

                        required property var modelData
                        readonly property var items: Center.packages[modelData.scope] ?? []

                        Layout.fillWidth: true
                        spacing: 4

                        Label {
                            text: `${group.modelData.title} · ${group.items.length}`
                            muted: true
                            weight: Font.Medium
                            Layout.topMargin: 6
                        }

                        Label {
                            visible: group.items.length === 0
                            text: "Nenhum pacote"
                            muted: true
                            size: 12
                            opacity: 0.7
                        }

                        Repeater {
                            model: group.items

                            delegate: RowLayout {
                                required property var modelData

                                Layout.fillWidth: true
                                spacing: 8

                                Icon {
                                    text: "package_2"
                                    size: 18
                                    color: Theme.fgMuted
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    weight: Font.Medium
                                }

                                Chip {
                                    visible: modelData.pending
                                    text: "pendente"
                                    tint: Theme.tertiary
                                    implicitHeight: 22
                                }

                                IconButton {
                                    icon: "delete"
                                    tint: Theme.error
                                    onClicked: Center.removePackage(modelData.name, group.modelData.scope)
                                }
                            }
                        }
                    }
                }

                Item {
                    Layout.fillHeight: true
                }

                Label {
                    Layout.fillWidth: true
                    text: "Pacotes que todo WillOS deve ter continuam em configuration.nix / home.nix, na base pública."
                    muted: true
                    size: 12
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
