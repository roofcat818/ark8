import { app, BrowserWindow, ipcMain } from "electron";
import path from "node:path";
import { fileURLToPath } from "node:url";

const RELAY = "https://kode-relay.apps.grok.bot";
const here = path.dirname(fileURLToPath(import.meta.url));

function createWindow(): BrowserWindow {
  const win = new BrowserWindow({
    width: 1280,
    height: 820,
    minWidth: 980,
    minHeight: 640,
    backgroundColor: "#060608",
    title: "KODE",
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(here, "preload.js"),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });
  const dev = process.env.VITE_DEV_SERVER_URL;
  if (dev) {
    void win.loadURL(dev);
  } else {
    void win.loadFile(path.join(here, "../dist/index.html"));
  }
  return win;
}

app.whenReady().then(() => {
  const win = createWindow();
  ipcMain.handle("relay-post", async (_event, route: string, body: unknown) => {
    const response = await fetch(`${RELAY}${route}`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body ?? {}),
    });
    const text = await response.text();
    let json: unknown = null;
    try {
      json = text ? JSON.parse(text) : null;
    } catch {
      json = null;
    }
    return { ok: response.ok, status: response.status, json };
  });
  const nudgeWindow = async () => {
    win.flashFrame(true);
    if (win.isMaximized() || win.isFullScreen()) {
      return { shakeDom: true };
    }
    const [origX, origY] = win.getPosition();
    const frames = [12, -12, 10, -10, 8, -8, 12, -6, 6, -4, 4, -2, 2, 0];
    for (const delta of frames) {
      win.setPosition(origX + delta, origY + (delta === 0 ? 0 : Math.round(delta / 3)));
      await new Promise((resolve) => setTimeout(resolve, 38));
    }
    win.setPosition(origX, origY);
    return { shakeDom: false };
  };
  ipcMain.handle("window-shake", nudgeWindow);
  ipcMain.handle("kode:nudgeWindow", nudgeWindow);
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});
