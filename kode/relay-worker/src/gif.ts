/**
 * KLIPY is called directly by the iOS app. Legacy GIPHY proxy routes stay retired.
 * The relay no longer searches, proxies or caches GIF media. The legacy routes answer 410 Gone.
 */
export const GIPHY_ROUTE_PREFIX = "/v1/gif/giphy/";

export function isRetiredGifRoute(path: string): boolean {
  return path === "/v1/gifs" || path === "/v1/gif" || path.startsWith(GIPHY_ROUTE_PREFIX);
}

export function retiredGifResponse(): Response {
  return new Response(JSON.stringify({ ok: false, c: "gif_proxy_retired", items: [] }), {
    status: 410,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}
