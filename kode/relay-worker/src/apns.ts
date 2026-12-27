import type { Env } from "./env";

const APNS_TOPIC = "app.kode.messenger.R2LHCCP78B.voip";
const TOKEN_RE = /^[0-9a-f]{64,200}$/;
const IDENTITY_RE = /^[0-9a-f]{64}$/;
const CALL_ID_RE = /^[0-9a-fA-F-]{8,64}$/;

let cachedJwt: { value: string; issuedAt: number } | null = null;

export function apnsConfigured(env: Env): boolean {
  return Boolean(env.APNS_KEY_ID && env.APNS_TEAM_ID && env.APNS_P8);
}

export function normalizeVoipToken(raw: string): string | null {
  const token = raw.trim().toLowerCase().replace(/[^0-9a-f]/g, "");
  return TOKEN_RE.test(token) ? token : null;
}

export function isIdentityHex(value: string): boolean {
  return IDENTITY_RE.test(value);
}

export function isCallID(value: string): boolean {
  return CALL_ID_RE.test(value);
}

export async function sendVoipPush(
  env: Env,
  deviceToken: string,
  payload: { callId: string; kind: string },
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!apnsConfigured(env)) return { ok: false, status: 503, c: "apns_unconfigured" };
  const jwt = await apnsJwt(env);
  if (!jwt) return { ok: false, status: 503, c: "apns_unconfigured" };
  const host = env.APNS_HOST?.trim() || "https://api.push.apple.com";
  const response = await fetch(`${host}/3/device/${deviceToken}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${jwt}`,
      "apns-topic": APNS_TOPIC,
      "apns-push-type": "voip",
      "apns-priority": "10",
      "apns-expiration": "0",
      "content-type": "application/json",
    },
    body: JSON.stringify({
      aps: {},
      callId: payload.callId,
      kind: payload.kind,
    }),
  });
  if (response.ok) return { ok: true };
  return { ok: false, status: 502, c: "apns_rejected" };
}

async function apnsJwt(env: Env): Promise<string | null> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedJwt && now - cachedJwt.issuedAt < 50 * 60) return cachedJwt.value;
  const keyID = env.APNS_KEY_ID?.trim() ?? "";
  const teamID = env.APNS_TEAM_ID?.trim() ?? "";
  const pem = env.APNS_P8 ?? "";
  if (!keyID || !teamID || !pem) return null;
  try {
    const key = await crypto.subtle.importKey(
      "pkcs8",
      pemToPkcs8(pem),
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"],
    );
    const header = b64url(JSON.stringify({ alg: "ES256", kid: keyID }));
    const claims = b64url(JSON.stringify({ iss: teamID, iat: now }));
    const signingInput = `${header}.${claims}`;
    const signature = await crypto.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      key,
      new TextEncoder().encode(signingInput),
    );
    const jwt = `${signingInput}.${b64urlBytes(new Uint8Array(signature))}`;
    cachedJwt = { value: jwt, issuedAt: now };
    return jwt;
  } catch {
    return null;
  }
}

function pemToPkcs8(pem: string): ArrayBuffer {
  const body = pem
    .replace(/-----BEGIN [^-]+-----/g, "")
    .replace(/-----END [^-]+-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

function b64url(text: string): string {
  return b64urlBytes(new TextEncoder().encode(text));
}

function b64urlBytes(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}
