import { contextBridge, ipcRenderer } from "electron";

contextBridge.exposeInMainWorld("kodeDesktop", {
  relayPost: (path: string, body: unknown) => ipcRenderer.invoke("relay-post", path, body),
  shake: () => ipcRenderer.invoke("window-shake"),
  platform: process.platform,
});
