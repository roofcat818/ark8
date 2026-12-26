export type FetchLike = (url: string) => Promise<{ ok: boolean; status: number; text: () => Promise<string> }>;

export interface FeedItem {
  id: string;
  source: string;
  title: string;
  author: string;
  videoUrl: string;
  embedUrl: string;
  playerUrl: string;
  directStreamUrl?: string;
  thumbnailUrl: string;
  publishedAt: string;
  category: string;
  isShort: boolean;
}

const TTL_MS = 5 * 60 * 1000;

export const DEFAULT_CHANNELS: Record<string, string[]> = {
  tech: ["UCBJycsmduvYEL83R_U4JriQ", "UCXuqSBlHAE6Xw-yeJA0Tunw"],
  comedy: ["UC-lHJZR3Gqxm24_Vd_AJ5Yw"],
  music: ["UC0C-w0YjGpqDXGB8IHb662A"],
  science: ["UCHnyfMqiRRG1u-2MsSQLbXA"],
  sports: ["UCqZQlzSHbVJrwrn5XvzrzcA"],
};

export function channelsFor(category: string, custom: string[]): string[] {
  const base =
    category === "all" || !DEFAULT_CHANNELS[category]
      ? Object.values(DEFAULT_CHANNELS).flat()
      : DEFAULT_CHANNELS[category];
  return [...new Set([...base, ...custom.filter((id) => /^UC[\w-]{20,}$/.test(id))])];
}

export function embedUrl(videoId: string): string {
  return `https://www.youtube-nocookie.com/embed/${videoId}?playsinline=1&rel=0&modestbranding=1&controls=1`;
}

export const RELAY_PUBLIC_BASE = (process.env.KODE_RELAY_PUBLIC_URL ?? "https://kode-relay.apps.grok.bot").replace(/\/$/, "");

export function isYouTubeId(value: string): boolean {
  return /^[A-Za-z0-9_-]{11}$/.test(value);
}

export function playerUrl(videoId: string, base = RELAY_PUBLIC_BASE): string {
  return `${base}/v1/feeds/player?v=${videoId}`;
}

export function playerPage(videoId: string, origin = RELAY_PUBLIC_BASE): string {
  const src = `https://www.youtube.com/embed/${videoId}?playsinline=1&rel=0&modestbranding=1&enablejsapi=1&origin=${origin}`;
  return `<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="referrer" content="strict-origin-when-cross-origin">
  <style>
    html, body { margin: 0; width: 100%; height: 100%; background: #060608; overflow: hidden; }
    iframe { border: 0; width: 100%; height: 100%; display: block; }
  </style>
</head>
<body>
  <iframe src="${src}" referrerpolicy="strict-origin-when-cross-origin" allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share" allowfullscreen></iframe>
</body>
</html>`;
}

export function parseYouTubeFeed(xml: string, category: string): FeedItem[] {
  const entries = xml.split("<entry>").slice(1);
  const items: FeedItem[] = [];
  for (const entry of entries) {
    const id = tag(entry, "yt:videoId");
    if (!id) continue;
    const link = attr(entry, "link", "href") ?? "";
    items.push({
      id,
      source: "youtube",
      title: decode(tag(entry, "title") ?? ""),
      author: decode(tag(entry, "name") ?? ""),
      videoUrl: `https://www.youtube.com/watch?v=${id}`,
      embedUrl: embedUrl(id),
      playerUrl: playerUrl(id),
      thumbnailUrl: `https://i.ytimg.com/vi/${id}/hqdefault.jpg`,
      publishedAt: tag(entry, "published") ?? "",
      category,
      isShort: link.includes("/shorts/"),
    });
  }
  return items;
}

export function channelIdFromInput(input: string): string | null {
  const trimmed = input.trim();
  const direct = trimmed.match(/(UC[\w-]{20,})/);
  if (direct?.[1]) return direct[1];
  return null;
}

export function handleFromInput(input: string): string | null {
  const trimmed = input.trim();
  const at = trimmed.match(/@([A-Za-z0-9._-]+)/);
  if (at?.[1]) return at[1];
  if (/^[A-Za-z0-9._-]+$/.test(trimmed) && !trimmed.startsWith("UC")) return trimmed;
  return null;
}

export function parseResolvedChannel(html: string): { channelId: string; title: string } | null {
  const id =
    html.match(/"channelId":"(UC[\w-]{20,})"/)?.[1] ??
    html.match(/\/channel\/(UC[\w-]{20,})/)?.[1];
  if (!id) return null;
  const title =
    html.match(/<meta property="og:title" content="([^"]+)"/)?.[1] ??
    html.match(/<title>([^<]+)<\/title>/)?.[1] ??
    id;
  return { channelId: id, title: decode(title.replace(/ - YouTube$/, "")) };
}

const MUSIC_HOSTS = new Set([
  "youtube.com",
  "www.youtube.com",
  "m.youtube.com",
  "music.youtube.com",
  "youtu.be",
  "open.spotify.com",
  "spotify.com",
  "music.apple.com",
]);

export function isAllowedMusicURL(value: string): boolean {
  try {
    const url = new URL(value);
    return url.protocol === "https:" && MUSIC_HOSTS.has(url.hostname.toLowerCase());
  } catch {
    return false;
  }
}

export function oembedEndpoint(songUrl: string): string | null {
  try {
    const host = new URL(songUrl).hostname.toLowerCase();
    if (host.includes("youtube.com") || host === "youtu.be") {
      return `https://www.youtube.com/oembed?format=json&url=${encodeURIComponent(songUrl)}`;
    }
    if (host.includes("spotify.com")) {
      return `https://open.spotify.com/oembed?url=${encodeURIComponent(songUrl)}`;
    }
    return null;
  } catch {
    return null;
  }
}

export function parseOembed(
  raw: string,
  songUrl: string,
): { title: string; artist: string; url: string; source: string } | null {
  try {
    const json = JSON.parse(raw) as { title?: string; author_name?: string };
    const title = (json.title ?? "").trim();
    if (!title) return null;
    const host = new URL(songUrl).hostname.toLowerCase();
    const source = host.includes("spotify") ? "spotify" : host.includes("apple") ? "appleMusic" : "youtube";
    return { title, artist: (json.author_name ?? "").trim(), url: songUrl, source };
  } catch {
    return null;
  }
}

export function parseLastFmNowPlaying(xml: string): { title: string; artist: string; url: string } | null {
  const item = xml.split("<item>").find((part) => part.includes("<title>"));
  if (!item) return null;
  const title = decode(tag(item, "title") ?? "");
  if (!title) return null;
  const parts = title.split(" – ");
  return {
    artist: parts.length > 1 ? (parts[0] ?? "") : "",
    title: parts.length > 1 ? parts.slice(1).join(" – ") : title,
    url: tag(item, "link") ?? "",
  };
}

export class MemoryCache<T> {
  private readonly items = new Map<string, { value: T; expiresAt: number }>();
  constructor(private readonly ttlMs = TTL_MS, private readonly now: () => number = () => Date.now()) {}

  get(key: string): T | undefined {
    const hit = this.items.get(key);
    if (!hit) return undefined;
    if (hit.expiresAt <= this.now()) {
      this.items.delete(key);
      return undefined;
    }
    return hit.value;
  }

  set(key: string, value: T): void {
    this.items.set(key, { value, expiresAt: this.now() + this.ttlMs });
  }
}

function tag(xml: string, name: string): string | null {
  const match = xml.match(new RegExp(`<${name}[^>]*>([\\s\\S]*?)</${name}>`));
  return match?.[1]?.trim() ?? null;
}

function attr(xml: string, name: string, attribute: string): string | null {
  const match = xml.match(new RegExp(`<${name}[^>]*${attribute}="([^"]+)"`));
  return match?.[1] ?? null;
}

function decode(value: string): string {
  return value
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'");
}
