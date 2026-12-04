import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// Aplicativos com interface: o que está instalado, a loja (nixpkgs e Flathub)
// e flakes customizados. Pacotes CLI continuam na aba Pacotes.
Item {
    id: root

    property string view: "installed"
    property var confirm

    // Global: o app é da base pública → pergunta se sai de todo WillOS ou só daqui.
    // Flatpak sai na hora (pede confirmação); o resto sai no próximo rebuild.
    function uninstall(managed: var, name: string): void {
        if (managed?.kind === "global")
            confirm.choose(`Remover ${name}?`,
                "Global: sai da base pública e de todas as máquinas WillOS (o rebuild envia a mudança).\nLocal: sai só deste computador; as outras máquinas continuam com ele.",
                "Global", () => Center.removeGlobal(managed.ref, managed.scope, "global"),
                "Local", () => Center.removeGlobal(managed.ref, managed.scope, "local"));
        else if (managed?.kind === "flatpak")
            confirm.open(`Desinstalar ${name}?`, "O aplicativo é removido agora da sua conta. Os dados em ~/.var/app continuam lá, caso você reinstale.", "Desinstalar", true, () => Center.flatpakUninstall(managed.ref));
        else
            Center.removeApp(managed);
    }

    // Cancela uma instalação que ainda está na fila.
    function cancel(managed: var): void {
        if (managed.kind === "global")
            Center.removeGlobal(managed.ref, managed.scope, "global");
        else
            Center.removeApp(managed);
    }

    // Desfaz uma remoção que ainda está na fila.
    function undo(app: var): void {
        const m = app.managed;
        if (app.removing === "global")
            Center.addGlobal(m.ref, m.scope);
        else if (m.kind === "global")
            Center.enableLocal(m.ref, m.scope);
        else if (m.kind === "pkg")
            Center.addPackage(m.ref, m.scope);
    }

    readonly property var flatpakField: Center.machine?.fields?.find(f => f.key === "flatpak.enable") ?? null
    readonly property bool flatpakQueued: flatpakField?.desired === true && !Center.flatpakAvailable

    function originLabel(app: var): string {
        const m = app.managed;
        if (m?.kind === "global")
            return "Global";
        if (m?.kind === "flatpak")
            return m.scope === "system" ? "Flatpak · sistema" : "Local · Flatpak";
        if (m?.kind === "flake")
            return "Local · flake";
        if (m)
            return "Local";
        return app.source === "flatpak" ? "Flatpak · sistema" : "Núcleo";
    }

    function statusLabel(app: var): string {
        if (app.disabled)
            return app.pending ? "volta no rebuild" : "removido daqui";
        if (app.removing)
            return `remoção ${app.removing === "global" ? "global" : "local"} pendente`;
        return app.pending ? "pendente" : "";
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing

        PageHeader {
            title: "Aplicativos"
            subtitle: "Global vale para todo WillOS (base pública); Local só para este computador."

            Segmented {
                value: root.view
                options: [
                    { value: "installed", label: "Instalados", icon: "apps" },
                    { value: "store", label: "Loja", icon: "storefront" },
                    { value: "flakes", label: "Flakes", icon: "ac_unit" }
                ]
                onPicked: v => root.view = v
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: ["installed", "store", "flakes"].indexOf(root.view)

            // ------------------------------------------------------------ Instalados
            Card {
                id: installedCard

                property string filter
                property string show: "all"

                readonly property var items: {
                    const q = filter.trim().toLowerCase();
                    return Center.apps.filter(a => {
                        const kind = a.managed?.kind;
                        if (show === "global" && kind !== "global")
                            return false;
                        if (show === "local" && (!kind || kind === "global"))
                            return false;
                        if (show === "core" && kind)
                            return false;
                        return !q || a.name.toLowerCase().includes(q) || a.id.toLowerCase().includes(q) || (a.comment ?? "").toLowerCase().includes(q);
                    });
                }

                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Field {
                        Layout.fillWidth: true
                        icon: "search"
                        placeholder: "Filtrar aplicativos instalados"
                        onTextChanged: installedCard.filter = text
                    }

                    Segmented {
                        value: installedCard.show
                        options: [
                            { value: "all", label: "Todos" },
                            { value: "global", label: "Global" },
                            { value: "local", label: "Local" },
                            { value: "core", label: "Núcleo" }
                        ]
                        onPicked: v => installedCard.show = v
                    }

                    IconButton {
                        icon: "refresh"
                        tooltip: "Recarregar"
                        onClicked: Center.refreshApps()
                    }
                }

                Label {
                    Layout.fillWidth: true
                    muted: true
                    size: 12
                    wrapMode: Text.WordWrap
                    text: Center.loadingApps && !Center.apps.length ? "Carregando…"
                        : `${installedCard.items.length} aplicativo(s). Núcleo (cadeado) é o próprio desktop do WillOS e só muda em configuration.nix / home.nix.`
                }

                ListView {
                    id: installedList

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    model: installedCard.items
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: AppRow {
                        id: appItem

                        required property var modelData

                        width: installedList.width
                        iconName: modelData.icon
                        title: modelData.name
                        detail: modelData.comment || modelData.id

                        Chip {
                            text: root.originLabel(appItem.modelData)
                            tint: appItem.modelData?.managed?.kind === "global" ? Theme.primary : appItem.modelData?.managed ? Theme.tertiary : Theme.fgMuted
                            implicitHeight: 24
                        }

                        Chip {
                            visible: text !== ""
                            text: root.statusLabel(appItem.modelData)
                            tint: appItem.modelData?.removing || (appItem.modelData?.disabled && !appItem.modelData?.pending) ? Theme.error : Theme.tertiary
                            implicitHeight: 24
                        }

                        Button {
                            visible: !appItem.modelData?.pending && !appItem.modelData?.disabled
                            kind: "tonal"
                            text: "Abrir"
                            icon: "open_in_new"
                            onClicked: Center.launchApp(appItem.modelData.id)
                        }

                        // Instalado: remover (Global pergunta Global/Local)
                        Button {
                            visible: !!appItem.modelData?.managed && !appItem.modelData?.removing && !appItem.modelData?.pending && !appItem.modelData?.disabled
                            enabled: !Center.jobRunning
                            kind: "danger"
                            text: appItem.modelData?.managed?.kind === "flatpak" ? "Desinstalar" : "Remover"
                            icon: "delete"
                            onClicked: root.uninstall(appItem.modelData.managed, appItem.modelData.name)
                        }

                        // Instalação na fila: cancelar
                        Button {
                            visible: !!appItem.modelData?.pending && !appItem.modelData?.disabled
                            kind: "danger"
                            text: "Cancelar"
                            icon: "close"
                            onClicked: root.cancel(appItem.modelData.managed)
                        }

                        // Remoção na fila: desfazer
                        Button {
                            visible: !!appItem.modelData?.removing && appItem.modelData?.managed?.kind !== "flake"
                            kind: "tonal"
                            text: "Desfazer"
                            icon: "undo"
                            onClicked: root.undo(appItem.modelData)
                        }

                        // Removido só daqui: reativar (ou desfazer a reativação)
                        Button {
                            visible: !!appItem.modelData?.disabled
                            kind: "tonal"
                            text: appItem.modelData?.pending ? "Desfazer" : "Reativar aqui"
                            icon: appItem.modelData?.pending ? "undo" : "restart_alt"
                            onClicked: appItem.modelData?.pending
                                ? Center.removeGlobal(appItem.modelData.managed.ref, appItem.modelData.managed.scope, "local")
                                : Center.enableLocal(appItem.modelData.managed.ref, appItem.modelData.managed.scope)
                        }

                        // Apps da base (ou Flatpak do sistema) não saem pelo Center.
                        Icon {
                            visible: !appItem.modelData?.managed
                            Layout.preferredWidth: 40
                            horizontalAlignment: Text.AlignHCenter
                            text: "lock"
                            size: 18
                            color: Theme.fgMuted
                            opacity: 0.6
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Loja
            Card {
                id: store

                property string source: "nix"
                property string scope: "user"
                property string where: "local"
                property string query
                property var results: []
                property int total: 0
                property bool searching: false
                property int searchId: 0

                // attr -> { where: global|local, scope }
                readonly property var installedNix: {
                    const set = {};
                    for (const s of ["system", "user"]) {
                        for (const p of (Center.packages[s] ?? []))
                            set[p.name] = { where: "local", scope: s };
                        for (const n of (Center.base[s]?.global ?? []))
                            set[n] = { where: "global", scope: s };
                    }
                    return set;
                }
                readonly property bool flathubBlocked: source === "flathub" && !Center.flatpakAvailable

                function search(): void {
                    const q = query.trim();
                    const id = ++searchId;
                    results = [];
                    total = 0;
                    if (q.length < 2 || flathubBlocked) {
                        searching = false;
                        return;
                    }
                    searching = true;
                    Center.call(source === "nix" ? ["pkg", "search", q] : ["flatpak", "search", q], d => {
                        if (id !== store.searchId)
                            return;
                        searching = false;
                        results = d?.results ?? [];
                        total = d?.total ?? 0;
                    });
                }

                onSourceChanged: search()
                spacing: 14

                Timer {
                    id: debounce

                    interval: 450
                    onTriggered: store.search()
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Field {
                        Layout.fillWidth: true
                        icon: "search"
                        placeholder: store.source === "nix" ? "Buscar no nixpkgs (ex.: gimp, obs-studio, krita)" : "Buscar no Flathub (ex.: Spotify, Discord, Bottles)"
                        onTextChanged: {
                            store.query = text;
                            debounce.restart();
                        }
                    }

                    Segmented {
                        value: store.source
                        options: [
                            { value: "nix", label: "nixpkgs", icon: "ac_unit" },
                            { value: "flathub", label: "Flathub", icon: "deployed_code" }
                        ]
                        onPicked: v => store.source = v
                    }

                    Segmented {
                        visible: store.source === "nix"
                        value: store.where
                        options: [
                            { value: "local", label: "Local", icon: "computer" },
                            { value: "global", label: "Global", icon: "public" }
                        ]
                        onPicked: v => store.where = v
                    }

                    Segmented {
                        visible: store.source === "nix"
                        value: store.scope
                        options: [
                            { value: "user", label: "Usuário", icon: "person" },
                            { value: "system", label: "Sistema", icon: "dns" }
                        ]
                        onPicked: v => store.scope = v
                    }

                    Button {
                        visible: store.source === "flathub" && Center.flatpakAvailable
                        enabled: !Center.jobRunning
                        kind: "tonal"
                        text: "Atualizar todos"
                        icon: "update"
                        onClicked: Center.flatpakUpdate()
                    }
                }

                Label {
                    Layout.fillWidth: true
                    visible: !store.flathubBlocked
                    muted: true
                    size: 12
                    wrapMode: Text.WordWrap
                    text: store.searching ? (store.source === "nix" ? "Buscando… a primeira busca avalia o nixpkgs inteiro e pode levar ~30 s." : "Buscando no Flathub…")
                        : store.query.trim().length < 2 ? (store.source !== "nix" ? "Apps do Flathub são instalados na hora, só nesta máquina e para a sua conta, sem rebuild."
                            : store.where === "global" ? "Global: o app entra na base pública e chega a todas as máquinas WillOS no próximo rebuild/sync."
                            : "Local: o app é instalado só neste computador, no próximo rebuild.")
                        : store.total > store.results.length ? `${store.total} resultados, mostrando os ${store.results.length} mais relevantes`
                        : `${store.total} resultado(s)`
                }

                // Flathub desligado
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 24
                    visible: store.flathubBlocked
                    spacing: 12

                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "deployed_code"
                        size: 48
                        color: Theme.fgMuted
                    }

                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.flatpakQueued ? "Flatpak na fila de mudanças" : "O Flatpak está desligado nesta máquina"
                        size: 17
                        weight: Font.DemiBold
                    }

                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.maximumWidth: 520
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        muted: true
                        text: root.flatpakQueued ? "Aplique as mudanças na barra abaixo. Depois do rebuild, o Flathub é configurado sozinho na primeira busca."
                            : "Ativar adiciona o Flatpak ao sistema (só neste computador, via willos-center.json). Ele entra na fila e passa a valer depois do rebuild."
                    }

                    Button {
                        Layout.alignment: Qt.AlignHCenter
                        visible: !root.flatpakQueued
                        text: "Ativar Flatpak"
                        icon: "power_settings_new"
                        onClicked: Center.setField("flatpak.enable", true)
                    }
                }

                ListView {
                    id: storeList

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !store.flathubBlocked
                    clip: true
                    spacing: 6
                    model: store.results
                    boundsBehavior: Flickable.StopAtBounds
                    opacity: store.searching ? 0.5 : 1

                    delegate: AppRow {
                        id: storeRow

                        required property var modelData
                        readonly property bool isNix: store.source === "nix"
                        readonly property var nixInfo: isNix ? (store.installedNix[modelData.attr] ?? null) : null
                        readonly property string where: isNix ? (nixInfo?.where ?? "") : (modelData.installed ?? "")

                        width: storeList.width
                        iconName: isNix ? "" : (modelData.id ?? "")
                        letter: (isNix ? modelData.pname : modelData.name) ?? "?"
                        title: isNix ? modelData.attr : modelData.name
                        version: modelData.version ?? ""
                        detail: isNix ? (modelData.description || "Sem descrição") : `${modelData.id} · ${modelData.description || "Sem descrição"}`

                        Chip {
                            visible: storeRow.where !== ""
                            text: !storeRow.isNix ? (storeRow.where === "system" ? "Flatpak · sistema" : "Local · Flatpak")
                                : storeRow.where === "global" ? "Global" : "Local"
                            icon: "check"
                            tint: Theme.success
                        }

                        Button {
                            visible: storeRow.where !== "" && (storeRow.isNix || storeRow.where === "user")
                            enabled: storeRow.isNix || !Center.jobRunning
                            kind: "danger"
                            text: storeRow.isNix ? "Remover" : "Desinstalar"
                            icon: "delete"
                            onClicked: storeRow.isNix
                                ? root.uninstall({ kind: storeRow.where === "global" ? "global" : "pkg", ref: storeRow.modelData.attr, scope: storeRow.nixInfo.scope }, storeRow.modelData.attr)
                                : root.uninstall({ kind: "flatpak", ref: storeRow.modelData.id }, storeRow.modelData.name)
                        }

                        Button {
                            visible: storeRow.where === ""
                            enabled: storeRow.isNix || !Center.jobRunning
                            kind: "tonal"
                            text: !storeRow.isNix ? "Instalar" : store.where === "global" ? "Adicionar (Global)" : "Adicionar (Local)"
                            icon: !storeRow.isNix ? "download" : store.where === "global" ? "public" : "add"
                            onClicked: !storeRow.isNix ? Center.flatpakInstall(storeRow.modelData.id)
                                : store.where === "global" ? Center.addGlobal(storeRow.modelData.attr, store.scope)
                                : Center.addPackage(storeRow.modelData.attr, store.scope)
                        }
                    }
                }
            }

            // ------------------------------------------------------------ Flakes
            RowLayout {
                spacing: Theme.spacing

                Card {
                    id: flakeForm

                    property var info: null
                    property bool inspecting: false
                    property bool adding: false
                    property string pkg: "default"
                    property string scope: "user"

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 14

                    function inspect(): void {
                        const url = urlField.text.trim();
                        if (!url)
                            return;
                        inspecting = true;
                        info = null;
                        Center.inspectFlake(url, d => {
                            inspecting = false;
                            if (d && !d.error) {
                                info = d;
                                pkg = d.packages[0]?.name ?? "default";
                            }
                        });
                    }

                    SectionTitle {
                        text: "Adicionar flake"
                        icon: "add_link"
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Field {
                            id: urlField

                            Layout.fillWidth: true
                            icon: "link"
                            placeholder: "github:dono/repo · git+https://… · path:/caminho"
                            onAccepted: flakeForm.inspect()
                            onTextChanged: flakeForm.info = null
                        }

                        Button {
                            text: "Inspecionar"
                            icon: "search"
                            busy: flakeForm.inspecting
                            enabled: !flakeForm.inspecting && urlField.text.trim() !== ""
                            onClicked: flakeForm.inspect()
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: !flakeForm.info
                        muted: true
                        size: 12
                        wrapMode: Text.WordWrap
                        text: flakeForm.inspecting ? "Baixando e avaliando o flake… pode levar um pouco na primeira vez."
                            : "O Center trava a versão exata (rev + hash) no willos-center.json, que fica só nesta máquina. O flake.nix público não muda."
                    }

                    // Sem flake inspecionado, segura o conteúdo no topo do card.
                    Item {
                        visible: !flakeForm.info
                        Layout.fillHeight: true
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: !!flakeForm.info
                        spacing: 10

                        Label {
                            Layout.fillWidth: true
                            text: (flakeForm.info?.description || "Sem descrição") + (flakeForm.info?.revision ? `  ·  rev ${flakeForm.info.revision}` : "")
                            muted: true
                            wrapMode: Text.WordWrap
                        }

                        Label {
                            text: `Pacotes para ${flakeForm.info?.system ?? ""}`
                            weight: Font.Medium
                        }

                        ListView {
                            id: flakePkgs

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            model: flakeForm.info?.packages ?? []
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: pkgRow

                                required property var modelData
                                readonly property bool selected: flakeForm.pkg === modelData.name

                                width: flakePkgs.width
                                implicitHeight: pkgLayout.implicitHeight + 16
                                radius: Theme.radiusSmall
                                color: selected ? Theme.alpha(Theme.primary, 0.14) : pkgMouse.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                                border.width: selected ? 1 : 0
                                border.color: Theme.primary

                                MouseArea {
                                    id: pkgMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: flakeForm.pkg = pkgRow.modelData.name
                                }

                                RowLayout {
                                    id: pkgLayout

                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 10

                                    Icon {
                                        text: pkgRow.selected ? "radio_button_checked" : "radio_button_unchecked"
                                        size: 18
                                        color: pkgRow.selected ? Theme.primary : Theme.fgMuted
                                    }

                                    Label {
                                        text: pkgRow.modelData.name
                                        weight: Font.DemiBold
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: [pkgRow.modelData.drv, pkgRow.modelData.description].filter(x => x).join(" · ")
                                        muted: true
                                        size: 12.5
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Field {
                                id: nameField

                                Layout.fillWidth: true
                                icon: "label"
                                placeholder: "Nome (opcional)"
                            }

                            Segmented {
                                value: flakeForm.scope
                                options: [
                                    { value: "user", label: "Usuário", icon: "person" },
                                    { value: "system", label: "Sistema", icon: "dns" }
                                ]
                                onPicked: v => flakeForm.scope = v
                            }

                            Button {
                                text: "Adicionar à fila"
                                icon: "add"
                                busy: flakeForm.adding
                                enabled: !flakeForm.adding
                                onClicked: {
                                    flakeForm.adding = true;
                                    Center.addFlake(urlField.text.trim(), flakeForm.pkg, nameField.text.trim(), flakeForm.scope, d => {
                                        flakeForm.adding = false;
                                        if (d && !d.error) {
                                            urlField.text = "";
                                            nameField.text = "";
                                        }
                                    });
                                }
                            }
                        }
                    }
                }

                Card {
                    Layout.preferredWidth: 380
                    Layout.fillHeight: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true

                        SectionTitle {
                            Layout.fillWidth: true
                            text: "Flakes desta máquina"
                            icon: "ac_unit"
                        }

                        IconButton {
                            visible: Center.flakes.length > 0
                            icon: "update"
                            tooltip: "Buscar versões novas de todos"
                            onClicked: Center.updateFlake("", null)
                        }
                    }

                    Label {
                        visible: Center.flakes.length === 0
                        text: "Nenhum flake customizado"
                        muted: true
                        size: 12
                        opacity: 0.7
                    }

                    Repeater {
                        model: Center.flakes

                        delegate: RowLayout {
                            required property var modelData

                            Layout.fillWidth: true
                            spacing: 8

                            Icon {
                                text: "ac_unit"
                                size: 18
                                color: Theme.fgMuted
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Label {
                                    text: modelData.name
                                    weight: Font.Medium
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: `${modelData.source} · ${modelData.package} · ${modelData.scope === "system" ? "sistema" : "usuário"}`
                                    muted: true
                                    size: 11.5
                                    elide: Text.ElideMiddle
                                }
                            }

                            Chip {
                                visible: modelData.pending
                                text: "pendente"
                                tint: Theme.tertiary
                                implicitHeight: 22
                            }

                            IconButton {
                                icon: "update"
                                tooltip: "Buscar versão nova"
                                onClicked: Center.updateFlake(modelData.name, null)
                            }

                            IconButton {
                                icon: "delete"
                                tint: Theme.error
                                onClicked: Center.removeFlake(modelData.name)
                            }
                        }
                    }

                    Item {
                        Layout.fillHeight: true
                    }

                    Label {
                        Layout.fillWidth: true
                        text: "O flake precisa exportar packages.<sistema>. Mudanças entram na fila e valem no próximo rebuild."
                        muted: true
                        size: 12
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }

    // Linha de app: ícone do tema (ou inicial), título, versão, descrição e ações à direita.
    component AppRow: Rectangle {
        id: appRow

        property string iconName
        property string letter: title
        property string title
        property string version
        property string detail
        default property alias actions: actionsRow.data

        readonly property string iconSource: iconName ? Quickshell.iconPath(iconName, true) : ""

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
                color: appIcon.status === Image.Ready ? "transparent" : Theme.alpha(Theme.primary, 0.12)

                Image {
                    id: appIcon

                    anchors.fill: parent
                    source: appRow.iconSource
                    sourceSize: Qt.size(80, 80)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: status === Image.Ready
                }

                Label {
                    anchors.centerIn: parent
                    visible: appIcon.status !== Image.Ready
                    text: (appRow.letter || "?").charAt(0).toUpperCase()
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
                        text: appRow.title
                        weight: Font.DemiBold
                        size: 15
                    }

                    Label {
                        visible: appRow.version !== ""
                        text: appRow.version
                        muted: true
                        size: 12
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: appRow.detail
                    muted: true
                    size: 12.5
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                id: actionsRow

                spacing: 8
            }
        }
    }
}
