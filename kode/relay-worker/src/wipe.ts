import type { Env } from "./env";

let wipeInFlight: Promise<void> | null = null;

/** One-shot cleanup. No public route. Tests set TEST_NO_KEEPALIVE and skip it. */
export function ensureWipeExceptCael(env: Env): Promise<void> {
  if (env.TEST_NO_KEEPALIVE === "1") return Promise.resolve();
  if (!wipeInFlight) {
    wipeInFlight = runWipe(env).catch((error) => {
      wipeInFlight = null;
      console.log("wipe_except_cael_failed");
      throw error;
    });
  }
  return wipeInFlight;
}

async function runWipe(env: Env): Promise<void> {
  const accounts = env.ACCOUNTS.get(env.ACCOUNTS.idFromName("accounts"));
  const planRes = await accounts.fetch("https://accounts/wipe-plan", { method: "POST", body: "{}" });
  const plan = (await planRes.json()) as {
    done?: boolean;
    abort?: boolean;
    keep?: { identity: string; inbox: string };
    drop?: Array<{ identity: string; inbox: string }>;
  };
  if (plan.done) return;
  if (plan.abort || !plan.keep) {
    console.log("wipe_except_cael_aborted");
    return;
  }

  const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
  const hubRes = await hub.fetch("https://hub/internal/wipe-except", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ identity: plan.keep.identity, inbox: plan.keep.inbox }),
  });
  const hubCounts = (await hubRes.json()) as {
    deletedCircles?: number;
    trimmedCircles?: number;
    deletedMailboxes?: number;
    deletedEnvelopes?: number;
  };

  const r2Deleted = await wipeBucket(env, plan.keep.identity);

  const finishRes = await accounts.fetch("https://accounts/wipe-finish", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ identity: plan.keep.identity }),
  });
  const finish = (await finishRes.json()) as { deletedAccounts?: number; ok?: boolean };
  if (!finish.ok) {
    console.log("wipe_except_cael_aborted");
    return;
  }
  console.log(
    JSON.stringify({
      wipe: "except_cael",
      deletedAccounts: finish.deletedAccounts ?? plan.drop?.length ?? 0,
      deletedCircles: hubCounts.deletedCircles ?? 0,
      trimmedCircles: hubCounts.trimmedCircles ?? 0,
      deletedMailboxes: hubCounts.deletedMailboxes ?? 0,
      deletedEnvelopes: hubCounts.deletedEnvelopes ?? 0,
      deletedObjects: r2Deleted,
    }),
  );
}

async function wipeBucket(env: Env, keepIdentity: string): Promise<number> {
  if (!env.FEED_BUCKET) return 0;
  const keepFeed = new Set<string>();
  let cursor: string | undefined;
  const objects: R2Object[] = [];
  do {
    const listed = await env.FEED_BUCKET.list({ cursor, limit: 200 });
    objects.push(...listed.objects);
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);

  for (const object of objects) {
    if (!object.key.startsWith("feed/")) continue;
    const head = object.customMetadata ? object : await env.FEED_BUCKET.head(object.key);
    if (head?.customMetadata?.author === keepIdentity) {
      keepFeed.add(object.key.slice("feed/".length));
    }
  }

  let deleted = 0;
  for (const object of objects) {
    if (keepObject(object, keepIdentity, keepFeed)) continue;
    await env.FEED_BUCKET.delete(object.key);
    deleted += 1;
  }
  return deleted;
}

function keepObject(object: R2Object, keepIdentity: string, keepFeed: Set<string>): boolean {
  if (object.key.includes(keepIdentity)) return true;
  if (object.key.startsWith("feed/")) return keepFeed.has(object.key.slice("feed/".length));
  if (object.key.startsWith("feedp/")) {
    const parent = object.key.slice("feedp/".length).split("/")[0] ?? "";
    return keepFeed.has(parent);
  }
  return false;
}
