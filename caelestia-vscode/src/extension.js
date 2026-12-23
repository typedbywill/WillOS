'use strict';
const vscode = require('vscode');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { parseScheme, buildTheme } = require('./theme');

const THEMES = { dark: 'Caelestia Dark', light: 'Caelestia Light' };

function schemePath() {
  const custom = vscode.workspace.getConfiguration('caelestia').get('schemePath', '').trim();
  if (custom) return custom.replace(/^~(?=\/|$)/, os.homedir());
  const state = process.env.XDG_STATE_HOME || path.join(os.homedir(), '.local', 'state');
  return path.join(state, 'caelestia', 'scheme.json');
}

function activate(context) {
  const log = vscode.window.createOutputChannel('Caelestia', { log: true });
  let watched;
  let timer;
  let nudges = [];
  let lastTheme;

  /** Regrava o tema do modo atual. Devolve o modo, ou undefined se não deu para ler. */
  function sync() {
    try {
      const scheme = parseScheme(fs.readFileSync(schemePath(), 'utf8'));
      const file = path.join(context.extensionPath, 'themes', `caelestia-${scheme.mode}.json`);
      const next = JSON.stringify(buildTheme(scheme), null, 2);
      // Outra janela pode já ter gravado a mesma paleta.
      const current = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
      if (current !== next) {
        // Grava no lugar: o VS Code só recarrega o tema em eventos de "alterado".
        fs.writeFileSync(file, next);
        log.info(`Tema ${scheme.mode} atualizado`);
      }
      return scheme.mode;
    } catch (err) {
      log.warn(`Cores mantidas: ${err.message}`);
      return undefined;
    }
  }

  async function followMode(mode) {
    if (!mode || !vscode.workspace.getConfiguration('caelestia').get('followMode', true)) return;
    // Aqui quem escolhe entre claro e escuro é o próprio VS Code.
    if (vscode.workspace.getConfiguration('window').get('autoDetectColorScheme')) return;
    const workbench = vscode.workspace.getConfiguration('workbench');
    const active = workbench.get('colorTheme');
    if (Object.values(THEMES).includes(active) && active !== THEMES[mode]) {
      await workbench.update('colorTheme', THEMES[mode], vscode.ConfigurationTarget.Global);
    }
  }

  // O tipo (claro/escuro) entra na chave porque o VS Code pode trocar de tema junto com o sistema.
  const themeKey = () =>
    `${vscode.workspace.getConfiguration('workbench').get('colorTheme')}|${vscode.window.activeColorTheme.kind}`;

  /**
   * O VS Code só observa o arquivo do tema ativo e guarda os outros em cache. Ao trocar de tema,
   * regrava os mesmos bytes para forçar a releitura; duas vezes porque o observador demora a subir.
   */
  function nudge() {
    nudges.forEach(clearTimeout);
    nudges = [250, 1500].map((ms) => setTimeout(() => {
      for (const mode of Object.keys(THEMES)) {
        const file = path.join(context.extensionPath, 'themes', `caelestia-${mode}.json`);
        try {
          // 'r+' não trunca, então ninguém lê o arquivo pela metade.
          fs.writeFileSync(file, fs.readFileSync(file), { flag: 'r+' });
        } catch (err) {
          log.warn(`Não consegui recarregar o tema ${mode}: ${err.message}`);
        }
      }
    }, ms));
  }

  const refresh = () => followMode(sync()).catch((err) => log.error(err));

  // fs.watchFile acompanha o caminho, então sobrevive a trocas atômicas (rename)
  // e funciona mesmo que o arquivo ainda não exista.
  function watch() {
    if (watched) fs.unwatchFile(watched, onChange);
    watched = schemePath();
    fs.watchFile(watched, { interval: 500 }, onChange);
  }
  function onChange() {
    clearTimeout(timer);
    timer = setTimeout(refresh, 50);
  }

  context.subscriptions.push(
    log,
    { dispose: () => { clearTimeout(timer); nudges.forEach(clearTimeout); fs.unwatchFile(watched, onChange); } },
    // Dispara também a cada recarga do tema; só interessa quando o tema em si mudou.
    vscode.window.onDidChangeActiveColorTheme(() => {
      if (themeKey() === lastTheme) return;
      lastTheme = themeKey();
      nudge();
    }),
    vscode.workspace.onDidChangeConfiguration((e) => {
      if (e.affectsConfiguration('caelestia')) { watch(); refresh(); }
    }),
    vscode.commands.registerCommand('caelestia.reload', refresh),
    vscode.commands.registerCommand('caelestia.activate', async () => {
      const mode = sync();
      if (!mode) {
        vscode.window.showErrorMessage(`Não consegui ler as cores do Caelestia em ${schemePath()}.`);
        return;
      }
      await vscode.workspace.getConfiguration('workbench')
        .update('colorTheme', THEMES[mode], vscode.ConfigurationTarget.Global);
    }),
  );

  lastTheme = themeKey();
  watch();
  refresh();
  nudge();
}

module.exports = { activate, deactivate() {} };
