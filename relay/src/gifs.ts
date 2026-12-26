const MAX_GIF_BYTES = 1_500_000;
const ALLOWED_HOSTS = new Set(['cdn.otakugifs.xyz', 'nekos.best']);

const TRENDING_REACTIONS = ['laugh', 'happy', 'love', 'cry', 'hug', 'dance', 'thumbsup', 'wink', 'facepalm', 'clap', 'cool', 'surprised'];

const SEARCH_ALIASES: Record<string, string> = {
  lol: 'laugh',
  laugh: 'laugh',
  laughing: 'laugh',
  happy: 'happy',
  joy: 'happy',
  love: 'love',
  heart: 'love',
  cry: 'cry',
  sad: 'sad',
  hug: 'hug',
  dance: 'dance',
  yes: 'yes',
  no: 'no',
  wink: 'wink',
  kiss: 'kiss',
  cool: 'cool',
  shock: 'surprised',
  wow: 'woah',
  angry: 'mad',
  mad: 'mad',
  sleep: 'sleep',
  wave: 'wave',
  clap: 'clap',
  facepalm: 'facepalm',
  shrug: 'shrug',
  party: 'celebrate',
  celebrate: 'celebrate',
};

export interface GifChannelItem {
  id: string;
  title: string;
  url: string;
  previewUrl: string;
  source: 'otakugifs' | 'nekos' | 'fallback';
}

function isAllowedGifUrl(raw: string): boolean {
  try {
    const url = new URL(raw);
    return url.protocol === 'https:' && ALLOWED_HOSTS.has(url.hostname) && url.pathname.toLowerCase().endsWith('.gif');
  } catch {
    return false;
  }
}

async function fetchJson(url: string): Promise<unknown> {
  const res = await fetch(url, {
    headers: { accept: 'application/json', 'user-agent': 'ARK8-Relay-GIF-Channel/1.0' },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`gif_upstream_${res.status}`);
  return res.json();
}

async function otakugif(reaction: string): Promise<GifChannelItem | null> {
  try {
    const data = (await fetchJson(`https://api.otakugifs.xyz/gif?reaction=${encodeURIComponent(reaction)}`)) as { url?: string };
    if (!data.url || !isAllowedGifUrl(data.url)) return null;
    return {
      id: `otaku-${reaction}-${data.url.split('/').pop()}`,
      title: reaction,
      url: data.url,
      previewUrl: data.url,
      source: 'otakugifs',
    };
  } catch {
    return null;
  }
}

async function nekosGif(reaction: string): Promise<GifChannelItem | null> {
  const category = reaction === 'laugh' ? 'happy' : reaction === 'love' ? 'smile' : 'happy';
  try {
    const data = (await fetchJson(`https://nekos.best/api/v2/${encodeURIComponent(category)}?amount=1`)) as {
      results?: { url?: string }[];
    };
    const url = data.results?.[0]?.url;
    if (!url || !isAllowedGifUrl(url)) return null;
    return {
      id: `nekos-${reaction}-${url.split('/').pop()}`,
      title: reaction,
      url,
      previewUrl: url,
      source: 'nekos',
    };
  } catch {
    return null;
  }
}

function unique(items: GifChannelItem[]): GifChannelItem[] {
  const seen = new Set<string>();
  const out: GifChannelItem[] = [];
  for (const item of items) {
    if (seen.has(item.url)) continue;
    seen.add(item.url);
    out.push(item);
  }
  return out;
}

export async function listTrendingGifs(): Promise<{ items: GifChannelItem[]; source: string }> {
  const settled = await Promise.all(TRENDING_REACTIONS.map((reaction) => otakugif(reaction)));
  const items = unique(settled.filter((item): item is GifChannelItem => item != null));
  if (items.length > 0) return { items, source: 'otakugifs' };
  const fallbackLive = unique((await Promise.all(['happy', 'smile', 'wave'].map(nekosGif))).filter((item): item is GifChannelItem => item != null));
  return { items: fallbackLive, source: fallbackLive.length > 0 ? 'nekos' : 'fallback' };
}

export async function searchGifs(query: string): Promise<{ items: GifChannelItem[]; source: string }> {
  const q = query.trim().toLowerCase();
  if (!q) return listTrendingGifs();
  const reaction = SEARCH_ALIASES[q] ?? (TRENDING_REACTIONS.includes(q) ? q : null);
  const reactions = reaction ? [reaction, reaction, reaction] : TRENDING_REACTIONS.filter((name) => name.includes(q)).slice(0, 6);
  const targets = reactions.length > 0 ? reactions : TRENDING_REACTIONS.slice(0, 6);
  const settled = await Promise.all(targets.map((name) => otakugif(name)));
  const items = unique(settled.filter((item): item is GifChannelItem => item != null));
  if (items.length > 0) return { items, source: 'otakugifs' };
  return listTrendingGifs();
}

export async function proxyGifBytes(rawUrl: string): Promise<{ bytes: Buffer; contentType: string }> {
  if (!isAllowedGifUrl(rawUrl)) {
    throw new Error('gif_host_blocked');
  }
  const res = await fetch(rawUrl, {
    headers: { accept: 'image/gif', 'user-agent': 'ARK8-Relay-GIF-Channel/1.0' },
    signal: AbortSignal.timeout(10000),
  });
  if (!res.ok) throw new Error(`gif_upstream_${res.status}`);
  const buf = Buffer.from(await res.arrayBuffer());
  if (buf.length < 6 || buf.length > MAX_GIF_BYTES) throw new Error('gif_size');
  const sig = buf.subarray(0, 6).toString('ascii');
  if (sig !== 'GIF87a' && sig !== 'GIF89a') throw new Error('gif_magic');
  return { bytes: buf, contentType: 'image/gif' };
}

export { isAllowedGifUrl, MAX_GIF_BYTES as RELAY_MAX_GIF_BYTES };
