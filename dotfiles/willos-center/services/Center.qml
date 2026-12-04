pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Ponte entre a interface e o `willosctl`. Toda leitura e escrita de estado
// passa por ele; a GUI nunca toca arquivos do sistema diretamente.
Singleton {
    id: root

    readonly property string ctl: Quickshell.env("WILLOSCTL") || "willosctl"

    property var status: null
    property var machine: null
    property var generations: []
    property var packages: ({ system: [], user: [] })
    property var changes: []
    property var appUpdates: null
    property var timezones: []
    property var apps: []
    property var base: ({ system: { global: [], disabled: [] }, user: { global: [], disabled: [] } })
    property var flakes: []
    property bool flatpakAvailable: false
    property bool loadingApps: false

    property bool loadingStatus: false
    property bool loadingMachine: false
    property bool checkingApps: false
    property string toast: ""

    // Tarefa longa (rebuild, rollback, update de inputs)
    property bool jobRunning: false
    property bool jobVisible: false
    property string jobTitle: ""
    property var jobResult: null
    property string jobPhase: ""
    property real jobStarted: 0
    readonly property ListModel jobLog: ListModel {}
    readonly property ListModel jobPhases: ListModel {}

    function notify(msg: string): void {
        toast = "";
        toast = msg;
    }

    // ---------------------------------------------------------------- chamadas

    Component {
        id: callComponent

        Process {
            id: proc

            property var callback

            stdout: StdioCollector {
                onStreamFinished: {
                    const lines = text.trim().split("\n");
                    let data = null;
                    try {
                        data = JSON.parse(lines[lines.length - 1] || "null");
                    } catch (e) {
                        data = { error: "Resposta inválida do willosctl" };
                    }
                    if (data && data.error)
                        root.notify(data.error);
                    if (proc.callback)
                        proc.callback(data);
                    proc.destroy();
                }
            }
        }
    }

    function call(args: var, callback: var): void {
        const p = callComponent.createObject(root, {
            command: [root.ctl, ...args],
            callback: callback
        });
        p.running = true;
    }

    // ---------------------------------------------------------------- leitura

    function refreshStatus(): void {
        loadingStatus = true;
        call(["status"], d => {
            loadingStatus = false;
            if (d && !d.error)
                status = d;
        });
    }

    function refreshMachine(force: bool): void {
        loadingMachine = true;
        call(force ? ["state", "--refresh"] : ["state"], d => {
            loadingMachine = false;
            if (d && !d.error) {
                machine = d;
                changes = d.changes;
                refreshApps(); // a avaliação traz os caminhos que identificam cada app
            }
        });
    }

    function refreshGenerations(): void {
        call(["generations"], d => {
            if (d && !d.error)
                generations = d.generations;
        });
    }

    function refreshPackages(): void {
        call(["pkg", "list"], d => {
            if (d && !d.error)
                packages = d;
        });
        call(["base", "list"], d => {
            if (d && !d.error)
                base = d;
        });
    }

    function refreshApps(): void {
        loadingApps = true;
        call(["apps"], d => {
            loadingApps = false;
            if (d && !d.error) {
                apps = d.apps;
                flakes = d.flakes;
                flatpakAvailable = d.flatpak?.available ?? false;
            }
        });
    }

    function refreshAll(): void {
        refreshStatus();
        refreshMachine(false);
        refreshGenerations();
        refreshPackages();
        refreshApps();
    }

    function checkAppUpdates(): void {
        checkingApps = true;
        call(["app-updates"], d => {
            checkingApps = false;
            if (d && !d.error)
                appUpdates = d;
        });
    }

    function loadTimezones(): void {
        if (timezones.length)
            return;
        call(["timezones"], d => {
            if (d && d.timezones)
                timezones = d.timezones;
        });
    }

    // ---------------------------------------------------------------- fila

    function afterQueueChange(d: var): void {
        if (d && !d.error) {
            changes = d.changes;
            refreshMachine(false);
            refreshPackages();
            refreshApps();
        }
    }

    function setField(key: string, value: var): void {
        const args = ["pending", "set", key];
        if (value !== null && value !== undefined)
            args.push(String(value));
        call(args, afterQueueChange);
    }

    function addPackage(attr: string, scope: string): void {
        call(["pkg", "add", attr, "--scope", scope, "--no-check"], d => {
            afterQueueChange(d);
            if (d && !d.error)
                notify(`${attr} adicionado à fila`);
        });
    }

    function removePackage(attr: string, scope: string): void {
        call(["pkg", "remove", attr, "--scope", scope], afterQueueChange);
    }

    // Apps da base. Global: apps.json, vale para todo WillOS (o rebuild faz o push).
    // Local: remove/reativa só nesta máquina (willos-center.json).
    function addGlobal(attr: string, scope: string): void {
        call(["base", "add", attr, "--scope", scope, "--no-check"], d => {
            afterQueueChange(d);
            if (d && !d.error)
                notify(`${attr} entra na base (Global) no próximo rebuild`);
        });
    }

    function removeGlobal(attr: string, scope: string, where: string): void {
        call(["base", where === "global" ? "remove" : "disable", attr, "--scope", scope], afterQueueChange);
    }

    function enableLocal(attr: string, scope: string): void {
        call(["base", "enable", attr, "--scope", scope], afterQueueChange);
    }

    // Flakes customizados (entram na fila, como os pacotes)
    function inspectFlake(url: string, callback: var): void {
        call(["flake", "inspect", url], callback);
    }

    function addFlake(url: string, pkg: string, name: string, scope: string, callback: var): void {
        const args = ["flake", "add", url, "--package", pkg, "--scope", scope];
        if (name)
            args.push("--name", name);
        call(args, d => {
            afterQueueChange(d);
            if (d && !d.error)
                notify("Flake adicionado à fila");
            if (callback)
                callback(d);
        });
    }

    function removeFlake(name: string): void {
        call(["flake", "remove", name], afterQueueChange);
    }

    function updateFlake(name: string, callback: var): void {
        call(name ? ["flake", "update", name] : ["flake", "update"], d => {
            afterQueueChange(d);
            if (d && !d.error)
                notify(d.changes.some(c => c.op === "update") ? "Nova versão na fila" : "O flake já está na versão mais recente");
            if (callback)
                callback(d);
        });
    }

    // Flatpak: imediato, fora do rebuild; roda como tarefa longa com log.
    function flatpakInstall(id: string): void {
        runJob(`Instalando ${id}`, ["flatpak", "install", id]);
    }

    function flatpakUninstall(id: string): void {
        runJob(`Removendo ${id}`, ["flatpak", "uninstall", id]);
    }

    function flatpakUpdate(): void {
        runJob("Atualizando apps Flatpak", ["flatpak", "update"]);
    }

    // Remove o que o Center instalou, qualquer que seja a origem.
    function removeApp(managed: var): void {
        if (!managed)
            return;
        if (managed.kind === "flatpak")
            flatpakUninstall(managed.ref);
        else if (managed.kind === "flake")
            removeFlake(managed.ref);
        else
            removePackage(managed.ref, managed.scope);
    }

    function launchApp(id: string): void {
        const entry = DesktopEntries.byId(id);
        if (entry)
            entry.execute();
        else
            notify("Não encontrei o atalho deste aplicativo");
    }

    function discardChanges(): void {
        call(["pending", "discard"], afterQueueChange);
    }

    // ---------------------------------------------------------------- tarefas longas

    Process {
        id: job

        stdout: SplitParser {
            onRead: line => root.handleEvent(line)
        }
        onExited: code => {
            root.jobRunning = false;
            if (!root.jobResult)
                root.jobResult = { ok: code === 0, code: code };
            root.refreshAll();
        }
    }

    function handleEvent(line: string): void {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            ev = { type: "log", line: line };
        }
        if (ev.type === "log") {
            jobLog.append({ line: ev.line, kind: "log" });
            if (jobLog.count > 5000)
                jobLog.remove(0, 500);
        } else if (ev.type === "phase") {
            jobPhase = ev.title;
            jobPhases.append({ phase: ev.phase, title: ev.title });
            jobLog.append({ line: ev.title, kind: "phase" });
        } else if (ev.type === "result") {
            jobResult = ev;
        } else if (ev.error) {
            jobResult = { ok: false, message: ev.error };
        }
    }

    function runJob(title: string, args: var): void {
        if (jobRunning)
            return;
        jobLog.clear();
        jobPhases.clear();
        jobResult = null;
        jobPhase = "Preparando…";
        jobTitle = title;
        jobStarted = Date.now();
        jobVisible = true;
        jobRunning = true;
        job.command = [ctl, ...args];
        job.running = true;
    }

    function apply(mode: string): void {
        runJob(mode === "test" ? "Testando configuração" : mode === "boot" ? "Preparando para o próximo boot" : "Aplicando mudanças", ["apply", "--mode", mode]);
    }

    function rollback(generation: int): void {
        runJob(`Restaurando geração #${generation}`, ["rollback", String(generation)]);
    }

    function updateInputs(inputs: var): void {
        runJob(inputs.length ? `Atualizando ${inputs.join(", ")}` : "Atualizando todos os inputs", ["update-inputs", ...inputs]);
    }

    function cancelJob(): void {
        if (jobRunning)
            job.signal(15);
    }

    // Mantém a fila em sincronia com mudanças feitas pelo `willosctl` no terminal.
    Timer {
        running: !root.jobRunning
        interval: 4000
        repeat: true
        onTriggered: root.call(["pending", "list"], d => {
            if (d && !d.error && JSON.stringify(d.changes) !== JSON.stringify(root.changes))
                root.afterQueueChange(d);
        })
    }

    Component.onCompleted: refreshAll()
}
