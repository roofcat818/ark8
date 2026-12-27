import { describe, expect, it } from "vitest";
import { makeIdentity, signedJson } from "./helpers";

describe("voip push gate", () => {
  it("stores a voip token and no-ops wake when APNs secrets are missing", async () => {
    const callee = await makeIdentity();
    const caller = await makeIdentity();
    const token = "ab".repeat(32);
    const registered = await signedJson(callee, "/v1/voip/register", { token });
    expect(registered.status).toBe(200);
    expect(((await registered.json()) as { ok: boolean }).ok).toBe(true);

    const calleeHex = await identityHex(callee.publicKey);
    const woke = await signedJson(caller, "/v1/voip/wake", {
      to: calleeHex,
      callId: "11111111-2222-3333-4444-555555555555",
    });
    expect(woke.status).toBe(200);
    const body = (await woke.json()) as { ok: boolean; sent: boolean; c?: string };
    expect(body.ok).toBe(true);
    expect(body.sent).toBe(false);
    expect(body.c).toBe("apns_unconfigured");
  });

  it("rejects a short voip token", async () => {
    const user = await makeIdentity();
    const bad = await signedJson(user, "/v1/voip/register", { token: "abcd" });
    expect(bad.status).toBe(400);
    expect(((await bad.json()) as { c: string }).c).toBe("bad_voip");
  });
});

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
