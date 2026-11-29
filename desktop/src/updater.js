// Atualizacao automatica do app de desktop pelas Releases do GitHub.
// Ao publicar uma tag v* o workflow sobe Concord-Setup.exe + latest.yml;
// aqui o app confere, baixa em segundo plano e pergunta se pode reiniciar.
const { app, dialog, Notification } = require("electron");
const { autoUpdater } = require("electron-updater");
const fs = require("fs");
const path = require("path");

const CHECK_EVERY_MS = 4 * 60 * 60 * 1000; // 4 horas
const LOG = path.join(app.getPath("userData"), "updater.log");

function log(...args) {
  const line = `[${new Date().toISOString()}] ${args.join(" ")}\n`;
  try {
    fs.appendFileSync(LOG, line);
  } catch {
    // sem log, sem problema
  }
}

let getWindow = () => null;
let manualCheck = false;
let promptOpen = false;

autoUpdater.autoDownload = true;
autoUpdater.disableWebInstaller = true; // usamos o instalador completo (Concord-Setup.exe)
autoUpdater.autoInstallOnAppQuit = true; // se escolher "Depois", instala ao sair
autoUpdater.logger = { info: log, warn: log, error: log, debug: () => {} };

autoUpdater.on("update-available", (info) => {
  log("atualizacao disponivel:", info.version);
  if (Notification.isSupported()) {
    new Notification({
      title: "Concord",
      body: `Baixando a versão ${info.version}…`,
      silent: true,
    }).show();
  }
});

autoUpdater.on("update-not-available", () => {
  log("app ja esta na ultima versao");
  if (manualCheck) {
    manualCheck = false;
    dialog.showMessageBox(getWindow() ?? undefined, {
      type: "info",
      title: "Concord",
      message: "Você já está na versão mais recente.",
      detail: `Versão ${app.getVersion()}`,
    });
  }
});

autoUpdater.on("update-downloaded", async (info) => {
  log("atualizacao baixada:", info.version);
  manualCheck = false;
  if (promptOpen) return;
  promptOpen = true;
  const { response } = await dialog.showMessageBox(getWindow() ?? undefined, {
    type: "info",
    title: "Atualização do Concord",
    message: `A versão ${info.version} do Concord está pronta.`,
    detail:
      "Reinicie para atualizar agora (leva alguns segundos). " +
      "Se escolher Depois, ela é instalada quando você fechar o Concord.",
    buttons: ["Reiniciar e atualizar", "Depois"],
    defaultId: 0,
    cancelId: 1,
  });
  promptOpen = false;
  if (response === 0) {
    setImmediate(() => autoUpdater.quitAndInstall(true, true));
  }
});

autoUpdater.on("error", (err) => {
  log("erro:", err?.message ?? String(err));
  if (manualCheck) {
    manualCheck = false;
    dialog.showMessageBox(getWindow() ?? undefined, {
      type: "warning",
      title: "Concord",
      message: "Não consegui procurar atualizações agora.",
      detail: "Verifique a internet e tente de novo mais tarde.",
    });
  }
});

function check() {
  autoUpdater.checkForUpdates().catch((e) => log("falha:", e?.message ?? e));
}

module.exports = {
  /** Comeca a conferir atualizacoes (so no app instalado/empacotado) */
  start(windowGetter) {
    getWindow = windowGetter;
    if (!app.isPackaged) {
      log("modo desenvolvimento: atualizador desligado");
      return;
    }
    setTimeout(check, 15000); // depois que o app ja abriu
    setInterval(check, CHECK_EVERY_MS);
  },
  /** "Procurar atualizacoes" no menu da bandeja */
  checkNow() {
    manualCheck = true;
    check();
  },
};
