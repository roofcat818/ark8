/// <reference types="vite/client" />

interface KodeDesktopBridge {
  relayPost: (path: string, body: unknown) => Promise<{ ok: boolean; status: number; json: any }>;
  shake: () => Promise<void>;
  nudgeWindow: () => Promise<{ shakeDom: boolean }>;
  platform: string;
}

interface Window {
  kodeDesktop?: KodeDesktopBridge;
}
