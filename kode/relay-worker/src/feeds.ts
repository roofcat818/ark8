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
