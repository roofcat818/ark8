const RELAY = "https://kode-relay.apps.grok.bot";

export async function relayPost(path: string, body: unknown): Promise<{ ok: boolean; status: number; json: any }> {
  if (window.kodeDesktop) return window.kodeDesktop.relayPost(path, body);
  const response = await fetch(`${RELAY}${path}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body ?? {}),
  });
  const json = await response.json().catch(() => null);
  return { ok: response.ok, status: response.status, json };
}
