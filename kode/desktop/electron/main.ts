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
  ipcMain.handle("window-shake", async () => {
    const [x, y] = win.getPosition();
    for (const delta of [12, -12, 8, -8, 4, -4, 0]) {
      win.setPosition(x + delta, y);
      await new Promise((resolve) => setTimeout(resolve, 28));
    }
  });
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});
