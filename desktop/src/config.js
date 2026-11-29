// Configuracao do app (mesmo formato que o site espera em window.desktopConfig)
const { app } = require("electron");
const fs = require("fs");
const path = require("path");

const FILE = path.join(app.getPath("userData"), "config.json");

const DEFAULTS = {
  firstLaunch: true,
  customFrame: true,
  minimiseToTray: true,
  startMinimisedToTray: false,
  spellchecker: true,
  hardwareAcceleration: true,
  discordRpc: false,
  windowState: { isMaximised: false },
  // proprio do Concord: ultimo endereco que funcionou (usado se o DNS falhar)
  lastServer: null,
};

let current = { ...DEFAULTS };
try {
  current = { ...DEFAULTS, ...JSON.parse(fs.readFileSync(FILE, "utf8")) };
} catch {
  // primeira execucao ou arquivo corrompido: usa o padrao
}

function save() {
  try {
    fs.mkdirSync(path.dirname(FILE), { recursive: true });
    fs.writeFileSync(FILE, JSON.stringify(current, null, 2));
  } catch (e) {
    console.error("nao consegui salvar a config:", e);
  }
}

module.exports = {
  get: () => current,
  set(partial) {
    current = { ...current, ...partial };
    save();
    return current;
  },
};
