export type FetchLike = (
  url: string,
  init?: { method?: string; body?: string; headers?: Record<string, string> },
) => Promise<{ ok: boolean; status: number; text: () => Promise<string> }>;

export interface FeedItem {
  id: string;
  source: string;
  sourceUrl: string;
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
  sports: ["UCiWLfSweyRNmLpgEHekhoAg"],
  gaming: ["UCKy1dAqELo0zrOtPkf0eTMw", "UCbu2SsF-Or3Rsn3NxqODImw"],
};

export const SHORTS_CHANNELS = [
  "UCX6OQ3DkcsbYNE6H8uQQuVA",
  "UCKy1dAqELo0zrOtPkf0eTMw",
  "UC0C-w0YjGpqDXGB8IHb662A",
  "UCBJycsmduvYEL83R_U4JriQ",
];

export function channelsFor(category: string, custom: string[]): string[] {
  const extras = custom.filter((id) => /^UC[\w-]{20,}$/.test(id));
  if (category === "all") return [...new Set([...SHORTS_CHANNELS, ...extras])];
  const base = DEFAULT_CHANNELS[category] ?? Object.values(DEFAULT_CHANNELS).flat();
  return [...new Set([...base, ...extras])];
}

export function filterFeedShape(items: FeedItem[], category: string): FeedItem[] {
  if (category === "all") return items.filter((item) => item.source === "youtube" && item.isShort);
  return items.filter((item) => item.source !== "youtube" || !item.isShort);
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
      sourceUrl: `https://www.youtube.com/watch?v=${id}`,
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
    if (hit.expiresAt <= this.now()) return undefined;
    return hit.value;
  }

  peek(key: string): T | undefined {
    return this.items.get(key)?.value;
  }

  isFresh(key: string): boolean {
    const hit = this.items.get(key);
    return !!hit && hit.expiresAt > this.now();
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

export function normalizeRegion(value: string | null): string {
  const region = (value ?? "").trim().toUpperCase();
  if (!region || region === "GLOBAL") return "GLOBAL";
  return /^[A-Z]{2}$/.test(region) ? region : "GLOBAL";
}

export function youtubePlayable(playerJson: string, region: string): boolean {
  try {
    const json = JSON.parse(playerJson) as {
      playabilityStatus?: { status?: string; playableInEmbed?: boolean; reason?: string };
    };
    const status = json.playabilityStatus;
    if (!status) return true;
    if (status.status === "LOGIN_REQUIRED" || /bot|sign in/i.test(status.reason ?? "")) return true;
    if (status.status !== "OK") return false;
    if (status.playableInEmbed === false) return false;
    if (region !== "GLOBAL" && /country|region/i.test(status.reason ?? "")) return false;
    return true;
  } catch {
    return false;
  }
}

export async function youtubeEmbeddable(
  videoId: string,
  region: string,
  fetchImpl: FetchLike,
): Promise<boolean> {
  try {
    const response = await fetchImpl("https://www.youtube.com/youtubei/v1/player?prettyPrint=false", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        context: { client: { clientName: "WEB", clientVersion: "2.20240101.00.00", hl: "en", gl: region === "GLOBAL" ? "US" : region } },
        videoId,
      }),
    });
    if (!response.ok) return true;
    return youtubePlayable(await response.text(), region);
  } catch {
    return true;
  }
}

export function parseDailymotion(raw: string, category: string): FeedItem[] {
  try {
    const json = JSON.parse(raw) as { list?: Array<Record<string, unknown>> };
    return (json.list ?? []).flatMap((item) => {
      const id = String(item.id ?? "");
      if (!id) return [];
      return [{
        id,
        source: "dailymotion",
        sourceUrl: `https://www.dailymotion.com/video/${id}`,
        title: String(item.title ?? id),
        author: String(item["owner.screenname"] ?? "Dailymotion"),
        videoUrl: `https://www.dailymotion.com/video/${id}`,
        embedUrl: `https://www.dailymotion.com/embed/video/${id}`,
        playerUrl: `https://www.dailymotion.com/embed/video/${id}`,
        thumbnailUrl: String(item.thumbnail_url ?? ""),
        publishedAt: new Date(Number(item.created_time ?? 0) * 1000).toISOString(),
        category,
        isShort: false,
      }];
    });
  } catch {
    return [];
  }
}

export function parseArchive(raw: string, category: string): FeedItem[] {
  try {
    const json = JSON.parse(raw) as { response?: { docs?: Array<Record<string, unknown>> } };
    return (json.response?.docs ?? []).flatMap((doc) => {
      const id = String(doc.identifier ?? "");
      if (!id) return [];
      const stream = `https://archive.org/download/${id}/${id}.mp4`;
      return [{
        id,
        source: "archive",
        sourceUrl: `https://archive.org/details/${id}`,
        title: String(doc.title ?? id),
        author: String(doc.creator ?? "Archive.org"),
        videoUrl: stream,
        embedUrl: stream,
        playerUrl: stream,
        directStreamUrl: stream,
        thumbnailUrl: `https://archive.org/services/img/${id}`,
        publishedAt: "",
        category,
        isShort: false,
      }];
    });
  } catch {
    return [];
  }
}

export function parsePeerTube(raw: string, category: string): FeedItem[] {
  try {
    const json = JSON.parse(raw) as { data?: Array<Record<string, unknown>> };
    return (json.data ?? []).flatMap((item) => {
      const id = String(item.uuid ?? item.shortUUID ?? "");
      if (!id) return [];
      const host = "https://framatube.org";
      const stream = `${host}/static/streaming-playlists/hls/${id}/master.m3u8`;
      return [{
        id,
        source: "peertube",
        sourceUrl: `${host}/w/${id}`,
        title: String(item.name ?? id),
        author: String((item.channel as { displayName?: string } | undefined)?.displayName ?? "PeerTube"),
        videoUrl: stream,
        embedUrl: `${host}/videos/embed/${id}`,
        playerUrl: `${host}/videos/embed/${id}`,
        directStreamUrl: stream,
        thumbnailUrl: item.thumbnailPath ? `${host}${String(item.thumbnailPath)}` : "",
        publishedAt: String(item.publishedAt ?? ""),
        category,
        isShort: false,
      }];
    });
  } catch {
    return [];
  }
}

export function mixFeeds(groups: FeedItem[][]): FeedItem[] {
  const mixed: FeedItem[] = [];
  const seen = new Set<string>();
  const max = Math.max(0, ...groups.map((group) => group.length));
  for (let i = 0; i < max; i++) {
    for (const group of groups) {
      const item = group[i];
      if (!item) continue;
      const key = `${item.source}:${item.id}`;
      if (seen.has(key)) continue;
      seen.add(key);
      mixed.push(item);
    }
  }
  return mixed;
}

function decode(value: string): string {
  return value
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'");
}
