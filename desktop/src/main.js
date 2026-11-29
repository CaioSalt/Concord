// Concord para desktop: janela propria que abre o servidor atual do Concord.
const {
  app,
  BrowserWindow,
  Menu,
  Tray,
  desktopCapturer,
  ipcMain,
  nativeImage,
  session,
  shell,
} = require("electron");
const path = require("path");

const config = require("./config");
const { resolveServer, isAlive, VALID } = require("./server");
const updater = require("./updater");

const ICON = path.join(__dirname, "..", "build", "icon.png");
const TRAY_ICON = path.join(__dirname, "..", "build", "tray.png");
const STARTED_HIDDEN = process.argv.includes("--hidden");

let win = null;
let tray = null;
let quitting = false;
let serverUrl = null;

if (!app.requestSingleInstanceLock()) {
  app.quit();
  process.exit(0);
}
if (!config.get().hardwareAcceleration) app.disableHardwareAcceleration();
app.setAppUserModelId("io.github.caiosalt.concord");

// ---------- janela ----------

function createWindow() {
  const cfg = config.get();
  win = new BrowserWindow({
    width: 1280,
    height: 760,
    minWidth: 480,
    minHeight: 300,
    show: false,
    frame: !cfg.customFrame,
    backgroundColor: "#191919",
    icon: ICON,
    title: "Concord",
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, "preload.js"),
      contextIsolation: true,
      sandbox: true,
      spellcheck: cfg.spellchecker,
    },
  });
  if (cfg.windowState.isMaximised) win.maximize();

  win.once("ready-to-show", () => {
    if (!(STARTED_HIDDEN && cfg.startMinimisedToTray)) win.show();
  });
  win.on("maximize", () => config.set({ windowState: { isMaximised: true } }));
  win.on("unmaximize", () => config.set({ windowState: { isMaximised: false } }));
  win.on("close", (e) => {
    if (!quitting && config.get().minimiseToTray) {
      e.preventDefault();
      win.hide();
    }
  });

  // Links para fora do servidor abrem no navegador padrao
  win.webContents.setWindowOpenHandler(({ url }) => {
    openExternal(url);
    return { action: "deny" };
  });
  win.webContents.on("will-navigate", (e, url) => {
    if (!isOurPage(url)) {
      e.preventDefault();
      openExternal(url);
    }
  });
  // Se o carregamento falhar (servidor reiniciou), procura o endereco novo
  win.webContents.on("did-fail-load", (_e, code, _desc, url, isMainFrame) => {
    if (isMainFrame && code !== -3 && url.startsWith("https://")) connect();
  });

  connect();
}

function isOurPage(url) {
  if (url.startsWith("file://")) return true;
  try {
    return serverUrl && new URL(url).origin === new URL(serverUrl).origin;
  } catch {
    return false;
  }
}

function openExternal(url) {
  if (/^https?:\/\//.test(url) || url.startsWith("mailto:")) shell.openExternal(url);
}

function showStatus(state) {
  win.loadFile(path.join(__dirname, "status.html"), { query: { state } });
}

// Procura o servidor (TXT do DuckDNS) e abre. Usa o ultimo endereco se o DNS falhar.
let connecting = false;
async function connect() {
  if (connecting || !win) return;
  connecting = true;
  showStatus("searching");
  try {
    let url = await resolveServer();
    if (!url || !(await isAlive(url))) {
      const last = config.get().lastServer;
      if (last && VALID.test(last) && (await isAlive(last))) url = last;
      else url = null;
    }
    if (url) {
      serverUrl = url;
      config.set({ lastServer: url });
      await win.loadURL(url);
    } else {
      showStatus("offline");
    }
  } catch {
    showStatus("offline");
  } finally {
    connecting = false;
  }
}

// A cada 2 min: se o celular reiniciou, o link muda - troca sozinho.
setInterval(async () => {
  if (!win || connecting || !serverUrl) return;
  const url = await resolveServer();
  if (url && url !== serverUrl && (await isAlive(url))) {
    serverUrl = url;
    config.set({ lastServer: url });
    win.loadURL(url);
  }
}, 120000);

// ---------- bandeja ----------

function createTray() {
  tray = new Tray(nativeImage.createFromPath(TRAY_ICON));
  tray.setToolTip("Concord");
  tray.setContextMenu(
    Menu.buildFromTemplate([
      { label: "Abrir Concord", click: showWindow },
      { label: "Recarregar", click: () => connect() },
      { label: "Procurar atualizações", click: () => updater.checkNow() },
      { label: `Versão ${app.getVersion()}`, enabled: false },
      { type: "separator" },
      { label: "Sair", click: () => { quitting = true; app.quit(); } },
    ]),
  );
  tray.on("click", showWindow);
}

function showWindow() {
  if (!win) return;
  if (win.isMinimized()) win.restore();
  win.show();
  win.focus();
}

// ---------- ponte com o site (window.native / window.desktopConfig) ----------

ipcMain.on("versions", (e) => {
  e.returnValue = {
    node: process.versions.node,
    chrome: process.versions.chrome,
    electron: process.versions.electron,
    desktop: app.getVersion(),
  };
});
ipcMain.on("minimise", () => win?.minimize());
ipcMain.on("maximise", () => (win?.isMaximized() ? win.unmaximize() : win?.maximize()));
ipcMain.on("close", () => win?.close());
ipcMain.on("retry", () => connect());
ipcMain.on("config:get", (e) => {
  const { lastServer, ...rest } = config.get();
  e.returnValue = rest;
});
ipcMain.on("config:set", (_e, partial) => {
  const allowed = [
    "firstLaunch", "customFrame", "minimiseToTray", "startMinimisedToTray",
    "spellchecker", "hardwareAcceleration", "discordRpc",
  ];
  const clean = {};
  for (const k of allowed) if (k in (partial || {})) clean[k] = partial[k];
  config.set(clean);
  if ("spellchecker" in clean) session.defaultSession.setSpellCheckerEnabled(!!clean.spellchecker);
});
ipcMain.handle("autostart:get", () => app.getLoginItemSettings().openAtLogin);
ipcMain.handle("autostart:set", (_e, value) => {
  app.setLoginItemSettings({ openAtLogin: !!value, args: ["--hidden"] });
  return app.getLoginItemSettings().openAtLogin;
});

// Compartilhar tela: o site mostra o proprio seletor (onceScreenPicker)
function setupScreenShare() {
  session.defaultSession.setDisplayMediaRequestHandler(async (_request, callback) => {
    try {
      const sources = await desktopCapturer.getSources({
        types: ["screen", "window"],
        thumbnailSize: { width: 320, height: 180 },
      });
      const list = sources.map((s, idx) => ({
        idx,
        name: s.name,
        isFullScreen: s.id.startsWith("screen:"),
        image: s.thumbnail.isEmpty() ? undefined : s.thumbnail.toDataURL(),
      }));
      const answer = new Promise((resolve) => {
        const timer = setTimeout(() => resolve({ idx: -1 }), 120000);
        ipcMain.once("screen-picker-callback", (_e, idx, audio) => {
          clearTimeout(timer);
          resolve({ idx, audio });
        });
      });
      win.webContents.send("screen-picker", list);
      const { idx, audio } = await answer;
      if (idx < 0 || !sources[idx]) return callback({});
      callback({
        video: sources[idx],
        audio: audio && process.platform === "win32" ? "loopback" : undefined,
      });
    } catch {
      callback({});
    }
  });
}

// Microfone, camera e notificacoes so para o servidor do Concord
function setupPermissions() {
  const allowed = new Set(["media", "notifications", "fullscreen", "clipboard-sanitized-write", "display-capture"]);
  session.defaultSession.setPermissionRequestHandler((wc, permission, cb, details) => {
    cb(allowed.has(permission) && isOurPage(details.requestingUrl || wc.getURL()));
  });
}

// ---------- ciclo de vida ----------

app.on("second-instance", showWindow);
app.on("before-quit", () => { quitting = true; });
app.on("window-all-closed", () => app.quit());

app.whenReady().then(() => {
  Menu.setApplicationMenu(null);
  setupPermissions();
  setupScreenShare();
  createTray();
  createWindow();
  updater.start(() => win);
});
