import { describe, expect, it } from "vitest";
import { mintTurnCredentials, resetTurnCookieForTests, STUN_ONLY_ICE } from "../src/turn";
import type { Env } from "../src/env";

describe("TURN credential minting", () => {
  it("returns STUN-only servers when secrets are missing", async () => {
    resetTurnCookieForTests();
    const result = await mintTurnCredentials({} as Env, async () => {
      throw new Error("should not fetch");
    });
    expect(result.turn).toBe(false);
    expect(result.iceServers).toEqual([{ urls: ["stun:stun.cloudflare.com:3478"] }]);
  });

  it("mints Cloudflare ICE servers with mocked fetch", async () => {
    resetTurnCookieForTests();
    const calls: string[] = [];
    const fakeFetch: typeof fetch = async (input, init) => {
      calls.push(String(input));
      expect(String(input)).toContain("/v1/turn/keys/kid-1/credentials/generate-ice-servers");
      expect((init?.headers as Record<string, string>).Authorization).toBe("Bearer token-1");
      expect(JSON.parse(String(init?.body))).toEqual({ ttl: 3600 });
      return new Response(
        JSON.stringify({
          iceServers: [
            { urls: ["stun:stun.cloudflare.com:3478"] },
            {
              urls: [
                "turn:turn.cloudflare.com:3478?transport=udp",
                "turn:turn.cloudflare.com:3478?transport=tcp",
                "turns:turn.cloudflare.com:443?transport=tcp",
              ],
              username: "user",
              credential: "pass",
            },
          ],
        }),
        { status: 201, headers: { "content-type": "application/json" } },
      );
    };
    const result = await mintTurnCredentials(
      { TURN_KEY_ID: "kid-1", TURN_KEY_API_TOKEN: "token-1" } as Env,
      fakeFetch,
    );
    expect(result.turn).toBe(true);
    expect(calls).toHaveLength(1);
    expect(JSON.stringify(result.iceServers)).toContain("turns:turn.cloudflare.com:443");
  });
});
