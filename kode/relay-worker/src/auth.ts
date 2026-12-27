import { AUTH_SKEW_MS } from "./constants";
import { b64urlToBytes, bytesToHex } from "./protocol";

export interface AuthOk {
  ok: true;
  identity: string;
  publicKey: Uint8Array;
}

export interface AuthFail {
  ok: false;
  status: number;
  code: string;
}

const HEADER_KEY = "x-kode-key";
const HEADER_TS = "x-kode-ts";
const HEADER_NONCE = "x-kode-nonce";
const HEADER_SIG = "x-kode-sig";

export function canonicalAuthPayload(
  method: string,
  pathWithQuery: string,
  ts: string,
  nonce: string,
  bodyHashHex: string,
): string {
  return ["kode-relay-auth-v1", method.toUpperCase(), pathWithQuery, ts, nonce, bodyHashHex].join("\n");
}

export async function sha256Hex(data: ArrayBuffer | Uint8Array): Promise<string> {
  const bytes = data instanceof Uint8Array ? data : new Uint8Array(data);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return bytesToHex(new Uint8Array(digest));
}

export async function identityId(publicKey: Uint8Array): Promise<string> {
  return sha256Hex(publicKey);
}

export async function verifyRequestAuth(
  request: Request,
  body: ArrayBuffer,
  now = Date.now(),
): Promise<AuthOk | AuthFail> {
  const keyB64 = request.headers.get(HEADER_KEY) ?? "";
  const ts = request.headers.get(HEADER_TS) ?? "";
  const nonce = request.headers.get(HEADER_NONCE) ?? "";
  const sigB64 = request.headers.get(HEADER_SIG) ?? "";
  if (!keyB64 || !ts || !nonce || !sigB64) {
    return { ok: false, status: 401, code: "unsigned" };
  }
  if (!/^[0-9]{10,16}$/.test(ts) || !/^[A-Za-z0-9_-]{16,128}$/.test(nonce)) {
    return { ok: false, status: 401, code: "bad_auth" };
  }
  const tsNum = Number(ts);
  if (!Number.isFinite(tsNum) || Math.abs(now - tsNum) > AUTH_SKEW_MS) {
    return { ok: false, status: 401, code: "stale_auth" };
  }
  const publicKey = b64urlToBytes(keyB64);
  const signature = b64urlToBytes(sigB64);
  if (!publicKey || publicKey.length !== 32 || !signature || signature.length !== 64) {
    return { ok: false, status: 401, code: "bad_auth" };
  }
  const url = new URL(request.url);
  const pathWithQuery = url.pathname + url.search;
  const bodyHash = await sha256Hex(body);
  const payload = canonicalAuthPayload(request.method, pathWithQuery, ts, nonce, bodyHash);
  try {
    const key = await crypto.subtle.importKey("raw", publicKey, { name: "Ed25519" }, false, ["verify"]);
    const valid = await crypto.subtle.verify(
      { name: "Ed25519" },
      key,
      signature,
      new TextEncoder().encode(payload),
    );
    if (!valid) return { ok: false, status: 401, code: "bad_sig" };
  } catch {
    return { ok: false, status: 401, code: "bad_sig" };
  }
  return { ok: true, identity: await identityId(publicKey), publicKey };
}

export function authHeadersFrom(request: Request): Headers {
  const headers = new Headers();
  for (const name of [HEADER_KEY, HEADER_TS, HEADER_NONCE, HEADER_SIG]) {
    const value = request.headers.get(name);
    if (value) headers.set(name, value);
  }
  return headers;
}
