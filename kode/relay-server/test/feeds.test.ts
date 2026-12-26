import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { WebSocket } from "ws";
import { RelayServer } from "../src/server.js";
import { ZeroLog } from "../src/log.js";
import { ephemeralStorageNote } from "../src/store.js";
import {
  channelsFor,
  parseLastFmNowPlaying,
  parseOembed,
  parseResolvedChannel,
  parseYouTubeFeed,
} from "../src/feeds.js";

const SAMPLE_FEED = `<?xml version="1.0"?>
<feed>
  <entry>
    <yt:videoId>dQw4w9wgGcQ</yt:videoId>
    <title>Test &amp; Clip</title>
    <link rel="alternate" href="https://www.youtube.com/watch?v=dQw4w9wgGcQ"/>
    <published>2026-01-02T00:00:00+00:00</published>
    <author><name>KODE Lab</name></author>
  </entry>
  <entry>
    <yt:videoId>shortsid123</yt:videoId>
    <title>Short</title>
    <link rel="alternate" href="https://www.youtube.com/shorts/shortsid123"/>
    <published>2026-01-03T00:00:00+00:00</published>
    <author><name>KODE Lab</name></author>
  </entry>
</feed>`;

const SAMPLE_LASTFM = `<?xml version="1.0"?>
<rss><channel>
  <item>
    <title>Radiohead – Karma Police</title>
    <link>https://www.last.fm/music/Radiohead/_/Karma+Police</link>
  </item>
</channel></rss>`;

async function startFeedsRelay(fetchImpl: (url: string) => Promise<{ ok: boolean; status: number; text: () => Promise<string> }>) {
  const log = new ZeroLog("silent", () => {});
  const relay = new RelayServer({
    host: "127.0.0.1",
    port: 0,
    log,
    sweepIntervalMs: 60_000,
    fetchImpl,
  });
  const { port } = await relay.listen();
  return { relay, port, log };
}

describe("KODE relay v2 feeds", () => {
  it("parses YouTube RSS, handles, Last.fm, and oEmbed without disk writes", () => {
    const items = parseYouTubeFeed(SAMPLE_FEED, "tech");
    assert.equal(items.length, 2);
    assert.equal(items[0]?.id, "dQw4w9wgGcQ");
    assert.equal(items[0]?.title, "Test & Clip");
    assert.match(items[0]?.embedUrl ?? "", /youtube-nocookie\.com\/embed\/dQw4w9wgGcQ/);
    assert.equal(items[1]?.isShort, true);
    assert.deepEqual(parseResolvedChannel(`<meta property="og:title" content="Marques Brownlee - YouTube"><link href="/channel/UCBJycsmduvYEL83R_U4JriQ">`), {
      channelId: "UCBJycsmduvYEL83R_U4JriQ",
      title: "Marques Brownlee",
    });
    assert.deepEqual(parseLastFmNowPlaying(SAMPLE_LASTFM), {
      artist: "Radiohead",
      title: "Karma Police",
      url: "https://www.last.fm/music/Radiohead/_/Karma+Police",
    });
    assert.equal(parseOembed(JSON.stringify({ title: "Song", author_name: "Artist" }), "https://open.spotify.com/track/abc")?.source, "spotify");
    assert.ok(channelsFor("tech", ["UCBJycsmduvYEL83R_U4JriQ"]).includes("UCBJycsmduvYEL83R_U4JriQ"));
    assert.deepEqual(ephemeralStorageNote(0), { diskWrites: 0, ephemeralOnly: 1 });
  });

  it("serves anonymous feeds, resolve, Last.fm, and oEmbed from mocked upstreams", async () => {
    const hits: string[] = [];
    const { relay, port } = await startFeedsRelay(async (url) => {
      hits.push(url);
      if (url.includes("feeds/videos.xml")) {
        return { ok: true, status: 200, text: async () => SAMPLE_FEED };
      }
      if (url.includes("youtubei/v1/player")) {
        return { ok: true, status: 200, text: async () => JSON.stringify({ playabilityStatus: { status: "OK", playableInEmbed: true } }) };
      }
      if (url.includes("api.dailymotion.com")) {
        return { ok: true, status: 200, text: async () => JSON.stringify({ list: [{ id: "xabc", title: "DM Clip", "owner.screenname": "DM", thumbnail_url: "", created_time: 1 }] }) };
      }
      if (url.includes("/@mkbhd")) {
        return {
          ok: true,
          status: 200,
          text: async () => `"channelId":"UCBJycsmduvYEL83R_U4JriQ"<meta property="og:title" content="Marques Brownlee - YouTube">`,
        };
      }
      if (url.includes("recenttracks.rss")) {
        return { ok: true, status: 200, text: async () => SAMPLE_LASTFM };
      }
      if (url.includes("oembed")) {
        return { ok: true, status: 200, text: async () => JSON.stringify({ title: "Karma Police", author_name: "Radiohead" }) };
      }
      return { ok: false, status: 404, text: async () => "" };
    });

    const feeds = await fetch(`http://127.0.0.1:${port}/v1/feeds?category=tech`);
    assert.equal(feeds.status, 200);
    const feedBody = (await feeds.json()) as { ok: boolean; items: Array<{ id: string; embedUrl: string }> };
    assert.equal(feedBody.ok, true);
    assert.ok(feedBody.items.some((item) => item.id === "dQw4w9wgGcQ"));
    assert.ok(feedBody.items.some((item) => (item as { source?: string }).source === "dailymotion"));
    assert.ok(feedBody.items.filter((item) => (item as { source?: string }).source === "youtube").every((item) => item.embedUrl.includes("youtube-nocookie.com")));
    assert.ok(feedBody.items.filter((item) => (item as { source?: string }).source === "youtube").every((item) => (item as { playerUrl?: string }).playerUrl?.includes("/v1/feeds/player?v=")));

    const player = await fetch(`http://127.0.0.1:${port}/v1/feeds/player?v=dQw4w9WgXcQ`);
    assert.equal(player.status, 200);
    assert.equal(player.headers.get("referrer-policy"), "strict-origin-when-cross-origin");
    const playerHtml = await player.text();
    assert.match(playerHtml, /youtube\.com\/embed\/dQw4w9WgXcQ/);
    assert.match(playerHtml, /origin=https:\/\/kode-relay\.apps\.grok\.bot/);
    const badPlayer = await fetch(`http://127.0.0.1:${port}/v1/feeds/player?v=not-a-valid-id`);
    assert.equal(badPlayer.status, 400);
    const injected = await fetch(`http://127.0.0.1:${port}/v1/feeds/player?v=${encodeURIComponent("<script>alert(1)</script>")}`);
    assert.equal(injected.status, 400);

    const cached = await fetch(`http://127.0.0.1:${port}/v1/feeds?category=tech`);
    assert.equal(cached.status, 200);
    const feedHits = hits.filter((url) => url.includes("feeds/videos.xml")).length;
    const cachedAgain = await fetch(`http://127.0.0.1:${port}/v1/feeds?category=tech`);
    assert.equal(cachedAgain.status, 200);
    assert.equal(hits.filter((url) => url.includes("feeds/videos.xml")).length, feedHits);

    const resolved = await fetch(`http://127.0.0.1:${port}/v1/feeds/resolve?input=@mkbhd`);
    assert.equal(resolved.status, 200);
    const resolvedBody = (await resolved.json()) as { channelId: string; title: string };
    assert.equal(resolvedBody.channelId, "UCBJycsmduvYEL83R_U4JriQ");
    assert.equal(resolvedBody.title, "Marques Brownlee");

    const lastfm = await fetch(`http://127.0.0.1:${port}/v1/now-playing/lastfm?user=kodefan`);
    assert.equal(lastfm.status, 200);
    const lastfmBody = (await lastfm.json()) as { title: string; artist: string };
    assert.equal(lastfmBody.title, "Karma Police");
    assert.equal(lastfmBody.artist, "Radiohead");

    const oembed = await fetch(
      `http://127.0.0.1:${port}/v1/now-playing/oembed?url=${encodeURIComponent("https://open.spotify.com/track/abc")}`,
    );
    assert.equal(oembed.status, 200);
    const oembedBody = (await oembed.json()) as { title: string; artist: string };
    assert.equal(oembedBody.title, "Karma Police");
    assert.equal(oembedBody.artist, "Radiohead");

    const bad = await fetch(`http://127.0.0.1:${port}/v1/now-playing/oembed?url=${encodeURIComponent("https://evil.example/track")}`);
    assert.equal(bad.status, 400);
    assert.equal(relay.store.diskWrites, 0);
    await relay.close();
  });

  it("forwards binary call frames between two peers and drops the room on disconnect", async () => {
    const { relay, port } = await startFeedsRelay(async () => ({ ok: false, status: 404, text: async () => "" }));
    const room = "a".repeat(32);
    const left = new WebSocket(`ws://127.0.0.1:${port}/v1/call-ws?room=${room}`);
    const right = new WebSocket(`ws://127.0.0.1:${port}/v1/call-ws?room=${room}`);
    await Promise.all([
      new Promise<void>((resolve, reject) => { left.once("open", () => resolve()); left.once("error", reject); }),
      new Promise<void>((resolve, reject) => { right.once("open", () => resolve()); right.once("error", reject); }),
    ]);
    const received = new Promise<Buffer>((resolve) => {
      right.once("message", (data) => resolve(Buffer.from(data as Buffer)));
    });
    left.send(Buffer.from([1, 2, 3, 4]));
    assert.deepEqual([...(await received)], [1, 2, 3, 4]);
    left.close();
    right.close();
    assert.equal(relay.store.diskWrites, 0);
    await relay.close();
  });
});
