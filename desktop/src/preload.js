// Ponte entre o site do Concord e o app: o site detecta window.native e ativa
// a barra de titulo propria, o seletor de tela e as opcoes de desktop.
const { contextBridge, ipcRenderer } = require("electron");

const versions = ipcRenderer.sendSync("versions");

contextBridge.exposeInMainWorld("native", {
  versions: {
    node: () => versions.node,
    chrome: () => versions.chrome,
    electron: () => versions.electron,
    desktop: () => versions.desktop,
  },
  minimise: () => ipcRenderer.send("minimise"),
  maximise: () => ipcRenderer.send("maximise"),
  close: () => ipcRenderer.send("close"),
  onceScreenPicker: (cb) =>
    ipcRenderer.once("screen-picker", (_e, sources) => cb(sources)),
  screenPickerCallback: (idx, audio) =>
    ipcRenderer.send("screen-picker-callback", Number(idx), !!audio),
  isWayland: () => false,
});

contextBridge.exposeInMainWorld("desktopConfig", {
  get: () => ipcRenderer.sendSync("config:get"),
  set: (partial) => ipcRenderer.send("config:set", partial),
  getAutostart: () => ipcRenderer.invoke("autostart:get"),
  setAutostart: (value) => ipcRenderer.invoke("autostart:set", !!value),
});

// usado pela tela de status local (status.html)
contextBridge.exposeInMainWorld("concordShell", {
  retry: () => ipcRenderer.send("retry"),
  close: () => ipcRenderer.send("close"),
  minimise: () => ipcRenderer.send("minimise"),
});
