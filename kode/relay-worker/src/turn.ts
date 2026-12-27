import { TURN_TTL_SEC } from "./constants";
import type { Env } from "./env";

export const STUN_ONLY_ICE = [
  {
    urls: ["stun:stun.cloudflare.com:3478"],
  },
];

let turnCookie: string | undefined;

export async function mintTurnCredentials(
  env: Env,
  fetchImpl: typeof fetch = fetch,
): Promise<{ iceServers: unknown[]; turn: boolean }> {
  const keyId = env.TURN_KEY_ID?.trim();
  const token = env.TURN_KEY_API_TOKEN?.trim();
  if (!keyId || !token) {
    return { iceServers: STUN_ONLY_ICE, turn: false };
  }
  const headers: Record<string, string> = {
    Authorization: `Bearer ${token}`,
    "Content-Type": "application/json",
  };
  if (turnCookie) headers.Cookie = turnCookie;
  const response = await fetchImpl(
    `https://rtc.live.cloudflare.com/v1/turn/keys/${encodeURIComponent(keyId)}/credentials/generate-ice-servers`,
    {
      method: "POST",
      headers,
      body: JSON.stringify({ ttl: TURN_TTL_SEC }),
    },
  );
  const setCookie = response.headers.get("Set-Cookie");
  if (setCookie) turnCookie = setCookie.split(";")[0];
  if (!response.ok) {
    return { iceServers: STUN_ONLY_ICE, turn: false };
  }
  const json = (await response.json()) as { iceServers?: unknown };
  const iceServers = Array.isArray(json.iceServers) ? json.iceServers : STUN_ONLY_ICE;
  return { iceServers, turn: iceServers !== STUN_ONLY_ICE };
}

export function resetTurnCookieForTests(): void {
  turnCookie = undefined;
}
