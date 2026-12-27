import { GIF_MAX_BYTES, GIF_PROXY_TTL_SEC } from "./constants";
import type { Env } from "./env";
import { MemoryCache } from "./cache";

export interface GifItem {
  id: string;
  previewUrl: string;
  mp4Url: string;
  title: string;
}

const gifBytes = new MemoryCache<{ bytes: Uint8Array; type: string }>(10 * 60 * 1000);

const GIPHY_HOST = /^(media[0-9]*|i)\.giphy\.com$/i;
const KLIPY_HOST = /^static[0-9]*\.klipy\.com$/i;

export function isAllowedGifHost(hostname: string, provider: "giphy" | "klipy" | "any" = "any"): boolean {
  const host = hostname.toLowerCase();
  if (provider === "giphy") return GIPHY_HOST.test(host);
  if (provider === "klipy") return KLIPY_HOST.test(host);
  return GIPHY_HOST.test(host) || KLIPY_HOST.test(host);
}

export function isAllowedGifURL(raw: string): URL | null {
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    return null;
  }
  if (url.protocol !== "https:") return null;
  if (url.username || url.password || url.port) return null;
  if (!isAllowedGifHost(url.hostname)) return null;
  return url;
}

export function gifProxySecret(env: Env): string {
  return (
    env.GIF_PROXY_SECRET?.trim() ||
    env.SFU_APP_TOKEN?.trim() ||
    env.TURN_KEY_API_TOKEN?.trim() ||
    "kode-gif-proxy-v1"
  );
}

export async function signGifSource(secret: string, source: string, exp: number): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const mac = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${exp}\n${source}`));
  return [...new Uint8Array(mac)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export async function verifyGifSignature(secret: string, source: string, exp: number, sig: string): Promise<boolean> {
  if (!/^[0-9a-f]{64}$/.test(sig)) return false;
  if (!Number.isFinite(exp) || exp * 1000 < Date.now()) return false;
  const expected = await signGifSource(secret, source, exp);
  if (expected.length !== sig.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ sig.charCodeAt(i);
  return diff === 0;
}

export async function proxiedGifURL(env: Env, publicBase: string, source: string): Promise<string> {
  if (!source) return "";
  const allowed = isAllowedGifURL(source);
  if (!allowed) return "";
  const exp = Math.floor(Date.now() / 1000) + GIF_PROXY_TTL_SEC;
  const sig = await signGifSource(gifProxySecret(env), allowed.toString(), exp);
  const base = publicBase.replace(/\/$/, "");
  return `${base}/v1/gif?src=${encodeURIComponent(allowed.toString())}&exp=${exp}&sig=${sig}`;
}

export async function rewriteGifItems(env: Env, publicBase: string, items: GifItem[]): Promise<GifItem[]> {
  const out: GifItem[] = [];
  for (const item of items) {
    out.push({
      ...item,
      previewUrl: await proxiedGifURL(env, publicBase, item.previewUrl),
      mp4Url: await proxiedGifURL(env, publicBase, item.mp4Url),
    });
  }
  return out.filter((item) => item.previewUrl || item.mp4Url);
}

export async function proxyGifFile(env: Env, url: URL, fetchImpl: typeof fetch = fetch): Promise<Response> {
  const source = url.searchParams.get("src") ?? "";
  const exp = Number(url.searchParams.get("exp") ?? "");
  const sig = url.searchParams.get("sig") ?? "";
  const allowed = isAllowedGifURL(source);
  if (!allowed) return json(400, { ok: false, c: "gif_host" });
  const ok = await verifyGifSignature(gifProxySecret(env), allowed.toString(), exp, sig);
  if (!ok) return json(403, { ok: false, c: "gif_sig" });

  const cached = gifBytes.get(allowed.toString());
  if (cached) {
    return fileResponse(cached.bytes, cached.type);
  }

  try {
    const upstream = await fetchImpl(allowed.toString(), {
      headers: { accept: "image/gif,image/webp,video/mp4,video/webm,*/*" },
    });
    if (!upstream.ok) return json(502, { ok: false, c: "gif_upstream" });
    const type = (upstream.headers.get("content-type") ?? "application/octet-stream").split(";")[0]!.trim();
    if (!isAllowedGifType(type)) return json(415, { ok: false, c: "gif_type" });
    const length = Number(upstream.headers.get("content-length") ?? "0");
    if (length > GIF_MAX_BYTES) return json(413, { ok: false, c: "too_large" });
    const buf = new Uint8Array(await upstream.arrayBuffer());
    if (buf.byteLength > GIF_MAX_BYTES) return json(413, { ok: false, c: "too_large" });
    gifBytes.set(allowed.toString(), { bytes: buf, type });
    return fileResponse(buf, type);
  } catch {
    return json(502, { ok: false, c: "gif_upstream" });
  }
}

export async function searchGifs(env: Env, query: string, fetchImpl: typeof fetch = fetch): Promise<GifItem[]> {
  const provider = (env.GIF_PROVIDER ?? "giphy").trim().toLowerCase();
  if (provider === "klipy" && env.KLIPY_API_KEY?.trim()) {
    return searchKlipy(env.KLIPY_API_KEY.trim(), query, fetchImpl);
  }
  return searchGiphy(query, fetchImpl);
}

async function searchGiphy(query: string, fetchImpl: typeof fetch): Promise<GifItem[]> {
  const endpoint = query
    ? `https://api.giphy.com/v1/gifs/search?api_key=sXpGFDGZs0Dv1mmNFvYaGUvYwKX0PWIh&q=${encodeURIComponent(query)}&limit=24&rating=pg`
    : "https://api.giphy.com/v1/gifs/trending?api_key=sXpGFDGZs0Dv1mmNFvYaGUvYwKX0PWIh&limit=24&rating=pg";
  const upstream = await fetchImpl(endpoint);
  if (!upstream.ok) return [];
  const payload = (await upstream.json()) as {
    data?: Array<{ id?: string; title?: string; images?: Record<string, { url?: string; mp4?: string }> }>;
  };
  return (payload.data ?? []).flatMap((gif) => {
    const preview = gif.images?.fixed_height?.url ?? gif.images?.original?.url ?? "";
    const mp4 = gif.images?.original_mp4?.mp4 ?? gif.images?.fixed_height?.mp4 ?? "";
    if (!gif.id || (!preview && !mp4)) return [];
    return [{ id: gif.id, previewUrl: preview, mp4Url: mp4, title: gif.title ?? "" }];
  });
}

async function searchKlipy(apiKey: string, query: string, fetchImpl: typeof fetch): Promise<GifItem[]> {
  const path = query
    ? `https://api.klipy.com/api/v1/${encodeURIComponent(apiKey)}/gifs/search?q=${encodeURIComponent(query)}&per_page=24&content_filter=high`
    : `https://api.klipy.com/api/v1/${encodeURIComponent(apiKey)}/gifs/trending?per_page=24&content_filter=high`;
  const upstream = await fetchImpl(path);
  if (!upstream.ok) return [];
  const payload = (await upstream.json()) as {
    data?: { data?: Array<Record<string, unknown>> };
  };
  const rows = payload.data?.data ?? [];
  return rows.flatMap((row) => {
    const id = row.id != null ? String(row.id) : typeof row.slug === "string" ? row.slug : "";
    const file = row.file && typeof row.file === "object" ? (row.file as Record<string, unknown>) : {};
    const preview = klipyGifURL(file.sm) ?? klipyGifURL(file.xs) ?? klipyGifURL(file.md) ?? "";
    const mp4 = klipyMp4URL(file.md) ?? klipyMp4URL(file.hd) ?? "";
    if (!id || (!preview && !mp4)) return [];
    return [{ id, previewUrl: preview, mp4Url: mp4, title: typeof row.title === "string" ? row.title : "" }];
  });
}

function klipyGifURL(slot: unknown): string | null {
  if (!slot || typeof slot !== "object") return null;
  const gif = (slot as Record<string, unknown>).gif;
  if (!gif || typeof gif !== "object") return null;
  const url = (gif as Record<string, unknown>).url;
  return typeof url === "string" ? url : null;
}

function klipyMp4URL(slot: unknown): string | null {
  if (!slot || typeof slot !== "object") return null;
  const mp4 = (slot as Record<string, unknown>).mp4;
  if (!mp4 || typeof mp4 !== "object") return null;
  const url = (mp4 as Record<string, unknown>).url;
  return typeof url === "string" ? url : null;
}

function isAllowedGifType(type: string): boolean {
  return (
    type === "image/gif" ||
    type === "image/webp" ||
    type === "image/png" ||
    type === "video/mp4" ||
    type === "video/webm" ||
    type === "application/octet-stream"
  );
}

function fileResponse(bytes: Uint8Array, type: string): Response {
  return new Response(bytes, {
    status: 200,
    headers: {
      "content-type": type,
      "cache-control": "private, max-age=300",
      "x-content-type-options": "nosniff",
    },
  });
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}
