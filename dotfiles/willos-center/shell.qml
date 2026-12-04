//@ pragma AppId willos-center
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.components
import qs.pages
import qs.services

ShellRoot {
    // `qs -c willos-center ipc call center show pacotes`
    IpcHandler {
        target: "center"

        function show(page: string): void {
            const pages = ["inicio", "sistema", "aplicativos", "pacotes", "maquina"];
            const i = pages.indexOf(page);
            if (i >= 0)
                win.page = i;
        }

        function rebuild(mode: string): void {
            Center.apply(mode || "switch");
        }
    }

    FloatingWindow {
        id: win

        property int page: Math.max(0, Math.min(4, parseInt(Quickshell.env("WILLOS_CENTER_PAGE") || "0") || 0))

        title: "WillOS Center"
        implicitWidth: 1240
        implicitHeight: 800
        minimumSize: Qt.size(980, 640)
        color: Theme.background

        onVisibleChanged: if (!visible) Qt.quit()

        Behavior on color {
            ColorAnimation { duration: Theme.anim }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Navegação
            ColumnLayout {
                Layout.fillHeight: true
                Layout.preferredWidth: 96
                Layout.topMargin: 24
                Layout.bottomMargin: 20
                spacing: 8

                // Foto de perfil: o mesmo ~/.face que o Caelestia usa no dashboard e no lock.
                // Recarrega sozinha quando a foto é trocada por lá; sem foto, mostra o "W".
                ClippingRectangle {
                    id: avatar

                    property int rev: 0

                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: 18
                    implicitWidth: 52
                    implicitHeight: 52
                    radius: 18
                    color: "transparent"

                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: Theme.primary }
                            GradientStop { position: 1; color: Theme.tertiary }
                        }
                    }

                    FileView {
                        path: `${Quickshell.env("HOME")}/.face`
                        watchChanges: true
                        printErrors: false
                        onFileChanged: avatar.rev++
                    }

                    WillosLogo {
                        anchors.centerIn: parent
                        visible: face.status !== Image.Ready
                        width: 32
                        height: 24
                        ringColour: Theme.fgPrimary
                        wingColour: Theme.fgPrimary
                    }

                    Image {
                        id: face

                        anchors.fill: parent
                        source: `file://${Quickshell.env("HOME")}/.face?rev=${avatar.rev}`
                        sourceSize: Qt.size(104, 104)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        smooth: true
                    }
                }

                Repeater {
                    model: [
                        { icon: "space_dashboard", label: "Início" },
                        { icon: "construction", label: "Sistema" },
                        { icon: "apps", label: "Aplicativos" },
                        { icon: "package_2", label: "Pacotes" },
                        { icon: "computer", label: "Máquina" }
                    ]

                    delegate: NavItem {
                        required property var modelData
                        required property int index

                        Layout.alignment: Qt.AlignHCenter
                        icon: modelData.icon
                        label: modelData.label
                        active: win.page === index
                        badge: index === 1 && Center.jobRunning ? 1 : 0
                        onClicked: win.page = index
                    }
                }

                Item {
                    Layout.fillHeight: true
                }

                NavItem {
                    Layout.alignment: Qt.AlignHCenter
                    icon: Center.jobRunning ? "progress_activity" : "terminal"
                    label: Center.jobRunning ? "Rodando" : "Log"
                    visible: Center.jobRunning || Center.jobResult !== null
                    active: Center.jobVisible
                    onClicked: Center.jobVisible = !Center.jobVisible
                }

                WillosLogo {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 8
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 24
                    Layout.maximumWidth: 32
                    Layout.maximumHeight: 24
                    clip: true
                    opacity: 0.85
                }
            }

            // Conteúdo
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 12
                Layout.rightMargin: 12
                Layout.bottomMargin: 12
                radius: Theme.radiusLarge
                color: Theme.surfaceContainerLow

                Behavior on color {
                    ColorAnimation { duration: Theme.anim }
                }

                Item {
                    id: content

                    anchors.fill: parent
                    anchors.margins: 32
                    anchors.bottomMargin: pendingBar.shown ? pendingBar.height + 32 : 20

                    Behavior on anchors.bottomMargin {
                        NumberAnimation { duration: Theme.anim; easing.type: Theme.easing }
                    }

                    Repeater {
                        model: [overview, system, apps, packages, machine]

                        delegate: Loader {
                            required property var modelData
                            required property int index

                            anchors.fill: parent
                            active: true
                            sourceComponent: modelData
                            visible: opacity > 0
                            opacity: win.page === index ? 1 : 0
                            transform: Translate {
                                y: win.page === index ? 0 : 16

                                Behavior on y {
                                    NumberAnimation { duration: Theme.anim; easing.type: Theme.easing }
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation { duration: Theme.anim }
                            }
                        }
                    }
                }

                PendingBar {
                    id: pendingBar

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 16
                }

                JobPanel {
                    anchors.fill: parent
                    confirm: dialog
                }

                // Toast de erro/aviso
                Rectangle {
                    id: toast

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 16
                    implicitWidth: Math.min(parent.width - 64, toastText.implicitWidth + 40)
                    implicitHeight: toastText.implicitHeight + 20
                    radius: height / 2
                    color: Theme.inverseSurface
                    opacity: 0
                    visible: opacity > 0

                    Label {
                        id: toastText

                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, toast.parent.width - 104)
                        text: Center.toast
                        color: Theme.surface
                        weight: Font.Medium
                    }

                    Behavior on opacity {
                        NumberAnimation { duration: Theme.anim }
                    }

                    Timer {
                        id: toastTimer

                        interval: 4500
                        onTriggered: toast.opacity = 0
                    }

                    Connections {
                        target: Center

                        function onToastChanged(): void {
                            if (Center.toast) {
                                toast.opacity = 1;
                                toastTimer.restart();
                            }
                        }
                    }
                }

                ConfirmDialog {
                    id: dialog

                    anchors.fill: parent
                    radius: parent.radius
                }
            }
        }

        Component {
            id: overview

            Overview {
                onNavigate: p => win.page = p
            }
        }

        Component {
            id: system

            System {
                confirm: dialog
            }
        }

        Component {
            id: apps

            Apps {
                confirm: dialog
            }
        }

        Component {
            id: packages

            Packages {}
        }

        Component {
            id: machine

            Machine {}
        }
    }
}
