import { describe, expect, it } from "vitest";
import { INVITE_TTL_MS, MAX_ENVELOPE_TTL_MS } from "../src/constants";
import { RamStore, type Clock } from "../src/store";

class ManualClock implements Clock {
  constructor(public t: number) {}
  now(): number {
    return this.t;
  }
  advance(ms: number): void {
    this.t += ms;
  }
}

describe("RAM store TTLs", () => {
  it("hard-expires undelivered envelopes at 24 hours", () => {
    const clock = new ManualClock(1_700_000_000_000);
    const store = new RamStore(clock);
    store.putEnvelope("a".repeat(64), "b".repeat(32), new Uint8Array(4096));
    expect(store.stats().envelopes).toBe(1);
    clock.advance(MAX_ENVELOPE_TTL_MS - 1);
    store.sweep();
    expect(store.stats().envelopes).toBe(1);
    clock.advance(2);
    store.sweep();
    expect(store.stats().envelopes).toBe(0);
    expect(store.diskWrites).toBe(0);
  });

  it("expires unused invite codes after 10 minutes", () => {
    const clock = new ManualClock(1_700_000_000_000);
    const store = new RamStore(clock);
    store.putInvite("c".repeat(64), new Uint8Array(4096));
    clock.advance(INVITE_TTL_MS + 1);
    expect(store.takeInvite("c".repeat(64))).toBeNull();
    expect(store.stats().invites).toBe(0);
  });
});
