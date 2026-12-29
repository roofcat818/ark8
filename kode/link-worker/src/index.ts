import { legalPath, renderLegal } from "./legal";

export interface Env {
  KODE_RELAY_BASE?: string;
  KODE_LINK_BASE?: string;
}

const APP_ID = "R2LHCCP78B.app.kode.messenger.R2LHCCP78B";
const RESERVED = new Set(["a", "l", "v1", "health", "invite", "meet", "group", "u", "alan", "gizlilik", "kvkk", "kosullar"]);

export function normalizeAlan(raw: string): string {
  return raw.toUpperCase().replace(/[^A-Z0-9]/g, "");
}

export function wellFormedAlan(raw: string): boolean {
  const code = normalizeAlan(raw);
  return code.length >= 4 && code.length <= 16;
}

export function normalizeUsername(raw: string): string | null {
  const username = raw.trim().toLowerCase();
  if (username.length < 3 || username.length > 20) return null;
  if (!/^[a-z0-9_.]+$/.test(username)) return null;
  if (RESERVED.has(username) || ["admin", "kode", "support", "system", "www"].includes(username)) return null;
  return username;
}

export function parsePath(pathname: string): { kind: "profile"; username: string } | { kind: "alan"; slug: string } | { kind: "aasa" } | { kind: "root" } | null {
  const path = pathname === "" ? "/" : pathname;
  if (path === "/.well-known/apple-app-site-association" || path === "/apple-app-site-association") return { kind: "aasa" };
  if (path === "/") return { kind: "root" };
  const parts = path.split("/").filter(Boolean);
  if (parts.length === 2 && parts[0] === "a" && wellFormedAlan(parts[1] ?? "")) {
    return { kind: "alan", slug: normalizeAlan(parts[1] ?? "") };
  }
  if (parts.length === 1) {
    const username = normalizeUsername(parts[0] ?? "");
    if (username) return { kind: "profile", username };
  }
  return null;
}

function landing(opts: { title: string; detail: string; openURL: string }): string {
  return `<!doctype html>
<html lang="tr">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${opts.title}</title>
<body style="margin:0;min-height:100vh;background:#0B111C;color:#F0F4FA;font-family:-apple-system,BlinkMacSystemFont,sans-serif;display:flex;align-items:center;justify-content:center">
  <main style="width:min(420px,92vw);padding:32px 24px;text-align:center">
    <div style="width:72px;height:72px;margin:0 auto 20px;border-radius:20px;background:#22C55E;color:#0B111C;font-weight:800;font-size:36px;line-height:72px">K</div>
    <h1 style="margin:0 0 8px;font-size:28px">KODE</h1>
    <p style="margin:0 0 24px;color:#9EADC2">${opts.detail}</p>
    <a href="${opts.openURL}" style="display:inline-block;background:#22C55E;color:#0B111C;text-decoration:none;font-weight:700;padding:14px 22px;border-radius:14px">KODE’de aç</a>
    <p style="margin:18px 0 0"><a href="https://apps.apple.com/app/kode" style="color:#22C55E">App Store</a></p>
    <p style="margin:12px 0 0;font-size:13px"><a href="/gizlilik" style="color:#9EADC2">Gizlilik</a> · <a href="/kvkk" style="color:#9EADC2">KVKK</a> · <a href="/kosullar" style="color:#9EADC2">Koşullar</a></p>
  </main>
</body>
</html>`;
}

async function alanExists(env: Env, slug: string): Promise<boolean | null> {
  const base = (env.KODE_RELAY_BASE ?? "https://kode-relay.kode-relay.workers.dev").replace(/\/$/, "");
  try {
    const res = await fetch(`${base}/v1/public/alan/${encodeURIComponent(slug)}`);
    if (!res.ok) return null;
    const body = (await res.json()) as { exists?: boolean };
    return body.exists === true;
  } catch {
    return null;
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("method", { status: 405 });
    }
    const legal = legalPath(url.pathname);
    if (legal) {
      return new Response(request.method === "HEAD" ? null : renderLegal(legal), {
        status: 200,
        headers: {
          "content-type": "text/html; charset=utf-8",
          "cache-control": "public, max-age=300",
          "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'",
          "x-content-type-options": "nosniff",
        },
      });
    }
    const parsed = parsePath(url.pathname);
    if (!parsed) return new Response("not found", { status: 404, headers: { "cache-control": "no-store" } });
    if (parsed.kind === "aasa") {
      return new Response(JSON.stringify({
        applinks: {
          apps: [],
          details: [{ appID: APP_ID, paths: ["NOT /gizlilik", "NOT /kvkk", "NOT /kosullar", "NOT /en/*", "/*", "/a/*"] }],
        },
      }), { status: 200, headers: { "content-type": "application/json", "cache-control": "no-store" } });
    }
    if (parsed.kind === "root") {
      return new Response(landing({
        title: "KODE",
        detail: "Uçtan uca şifreli mesajlaşma.",
        openURL: "kode://",
      }), { status: 200, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
    }
    if (parsed.kind === "profile") {
      return new Response(landing({
        title: `@${parsed.username} · KODE`,
        detail: `@${parsed.username} profilini KODE’de aç.`,
        openURL: `kode://u/${parsed.username}`,
      }), { status: 200, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
    }
    const exists = await alanExists(env, parsed.slug);
    const detail = exists === false
      ? "Bu Alan daveti bulunamadı veya süresi doldu."
      : "Alan davetini KODE’de aç.";
    return new Response(landing({
      title: "Alan daveti · KODE",
      detail,
      openURL: `kode://alan/${parsed.slug}`,
    }), { status: exists === false ? 404 : 200, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
  },
};
