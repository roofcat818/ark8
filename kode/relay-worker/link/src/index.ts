interface Env {
  RELAY: Fetcher;
}

const USERNAME_RE = /^[a-z0-9_.]{3,20}$/;
const SLUG_RE = /^[a-z0-9]{6,16}$/;
const TEAM_APP_ID = "R2LHCCP78B.app.kode.messenger.R2LHCCP78B";

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname === "" ? "/" : url.pathname;

    if (request.method === "GET" && (path === "/.well-known/apple-app-site-association" || path === "/apple-app-site-association")) {
      return appleAppSiteAssociation();
    }
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("Method Not Allowed", { status: 405 });
    }
    if (path === "/" || path === "") {
      return landingPage({ title: "KODE", nick: "KODE", kodeAdi: "", scheme: "kode://", kind: "invite" });
    }
    if (path.startsWith("/a/") || path.startsWith("/l/alan/") || path.startsWith("/l/group/")) {
      const slug = path.split("/").filter(Boolean).pop()?.toLowerCase() ?? "";
      if (!SLUG_RE.test(slug) && slug.length < 6) {
        return new Response("Not Found", { status: 404 });
      }
      return landingPage({
        title: "KODE daveti",
        nick: "KODE",
        kodeAdi: "",
        scheme: `kode://a/${slug}`,
        kind: "invite",
      });
    }

    const username = profileUsername(path);
    if (!username) return new Response("Not Found", { status: 404 });
    const preview = await env.RELAY.fetch(`https://relay/v1/public/profile/${encodeURIComponent(username)}`);
    const body = preview.ok
      ? ((await preview.json()) as { displayName?: string; username?: string; hidden?: boolean })
      : null;
    const nick = body?.displayName?.trim() || "KODE";
    const kodeAdi = body?.hidden ? "" : (body?.username ?? username);
    return landingPage({
      title: nick,
      nick,
      kodeAdi,
      scheme: `kode://u/${username}`,
      kind: "profile",
    });
  },
};

function profileUsername(path: string): string | null {
  const raw = path.startsWith("/l/u/") ? path.slice("/l/u/".length) : path.slice(1);
  const username = decodeURIComponent(raw).trim().toLowerCase();
  return USERNAME_RE.test(username) ? username : null;
}

function appleAppSiteAssociation(): Response {
  const body = {
    applinks: {
      apps: [],
      details: [
        {
          appID: TEAM_APP_ID,
          appIDs: [TEAM_APP_ID],
          paths: ["/a/*", "/l/*", "/*"],
          components: [
            { "/": "/.well-known/*", exclude: true },
            { "/": "/", exclude: true },
            { "/": "/a/*" },
            { "/": "/l/*" },
            { "/": "/*" },
          ],
        },
      ],
    },
  };
  return new Response(JSON.stringify(body), {
    status: 200,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}

function landingPage(input: {
  title: string;
  nick: string;
  kodeAdi: string;
  scheme: string;
  kind: "profile" | "invite";
}): Response {
  const letter = (input.nick.trim()[0] || "K").toUpperCase();
  const handle = input.kodeAdi ? `@${escapeHtml(input.kodeAdi)}` : "";
  const subtitle = input.kind === "invite" ? "Seni KODE’ye davet etti" : "KODE’de seni bekliyor";
  const html = `<!doctype html>
<html lang="tr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${escapeHtml(input.title)}</title>
  <style>
    :root { color-scheme: dark; }
    body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: #0B111C; color: #E6EDF7; font-family: ui-rounded, "SF Pro Rounded", system-ui, sans-serif; }
    .card { width: min(420px, calc(100vw - 32px)); background: #131B29; border: 1px solid #243047; border-radius: 24px; padding: 28px 22px 24px; text-align: center; box-shadow: 0 0 80px rgba(34,197,94,.12); }
    .icon { width: 72px; height: 72px; margin: 0 auto 18px; border-radius: 20px; background: linear-gradient(160deg, #0B111C, #122033); display: grid; place-items: center; color: #22C55E; font-weight: 800; font-size: 34px; box-shadow: inset 0 0 24px rgba(34,197,94,.25); }
    .avatar { width: 72px; height: 72px; margin: 0 auto 12px; border-radius: 22px; background: #1A2436; display: grid; place-items: center; font-size: 28px; font-weight: 700; color: #6EE7A8; border: 1px solid #243047; }
    h1 { margin: 0; font-size: 24px; }
    .handle { margin: 6px 0 0; color: #8A97AD; }
    .sub { margin: 14px 0 22px; color: #8A97AD; font-size: 14px; }
    a.primary { display: block; text-decoration: none; background: #22C55E; color: #04110a; font-weight: 700; border-radius: 16px; padding: 14px 16px; }
    .note { margin: 14px 0 0; color: #8A97AD; font-size: 13px; }
  </style>
</head>
<body>
  <main class="card">
    <div class="icon">K</div>
    <div class="avatar">${escapeHtml(letter)}</div>
    <h1>${escapeHtml(input.nick)}</h1>
    ${handle ? `<p class="handle">${handle}</p>` : ""}
    <p class="sub">${subtitle}</p>
    <a class="primary" href="${escapeHtml(input.scheme)}">KODE’de aç</a>
    <p class="note">Uygulama yüklü değil mi? KODE’yi yükledikten sonra bu bağlantıyı yeniden aç.</p>
  </main>
  <script>
    (function () {
      var key = "kode.autoopen";
      if (sessionStorage.getItem(key)) return;
      sessionStorage.setItem(key, "1");
      location.replace(${JSON.stringify(input.scheme)});
    })();
  </script>
</body>
</html>`;
  return new Response(html, {
    status: 200,
    headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" },
  });
}

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}
