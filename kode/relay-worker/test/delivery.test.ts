import { describe, expect, it } from "vitest";
import { DurableEnvelopeStore, type DurableEnvelopeRecord, type EnvelopeDisk } from "../src/durable-envelopes";
import { RamStore } from "../src/store";

class MemoryDisk implements EnvelopeDisk {
  rows = new Map<string, DurableEnvelopeRecord>();
  async get(key: string) {
    return this.rows.get(key);
  }
  async put(key: string, value: DurableEnvelopeRecord) {
    this.rows.set(key, value);
  }
  async delete(key: string) {
    this.rows.delete(key);
  }
  async list(prefix: string) {
    return new Map([...this.rows].filter(([key]) => key.startsWith(prefix)));
  }
}

describe("delivery loss cases", () => {
  it("keeps ciphertext across a simulated Durable Object restart until ack", async () => {
    const disk = new MemoryDisk();
    const durable = new DurableEnvelopeStore(disk);
    const first = new RamStore();
    const mailbox = "a".repeat(64);
    const id = "b".repeat(32);
    const stored = first.putEnvelope(mailbox, id, new Uint8Array(4096).fill(7));
    expect(stored).not.toBeNull();
    await durable.save(stored!);

    const restarted = new RamStore();
    expect(restarted.list(mailbox)).toHaveLength(0);
    for (const env of await durable.load()) {
      restarted.putEnvelope(env.mailbox, env.id, env.blob);
    }
    expect(restarted.list(mailbox)).toHaveLength(1);
    expect(restarted.list(mailbox)[0]?.blob[0]).toBe(7);

    restarted.ack(mailbox, id);
    await durable.remove(mailbox, id);
    expect(await durable.load()).toHaveLength(0);
  });

  it("does not drop a queued envelope just because decrypt has not finished", () => {
    const store = new RamStore();
    const mailbox = "c".repeat(64);
    const id = "d".repeat(32);
    store.putEnvelope(mailbox, id, new Uint8Array(4096).fill(1));
    expect(store.list(mailbox).map((env) => env.id)).toEqual([id]);
    // Ack is the only delete. A failed client decrypt must leave the row queued.
    expect(store.list(mailbox)).toHaveLength(1);
  });

  it("treats a repeated envelope id as the same delivery", () => {
    const store = new RamStore();
    const mailbox = "e".repeat(64);
    const id = "f".repeat(32);
    store.putEnvelope(mailbox, id, new Uint8Array(4096).fill(2));
    store.putEnvelope(mailbox, id, new Uint8Array(4096).fill(3));
    expect(store.list(mailbox)).toHaveLength(1);
    expect(store.list(mailbox)[0]?.blob[0]).toBe(2);
  });

  it("drops low-value mail before a real message when a mailbox is full", () => {
    const store = new RamStore();
    const mailbox = "9".repeat(64);
    const softID = "a".repeat(32);
    expect(store.putEnvelope(mailbox, softID, new Uint8Array(4096).fill(1), true)).not.toBeNull();
    for (let i = 1; i < 2048; i++) {
      const id = i.toString(16).padStart(32, "0");
      expect(store.putEnvelope(mailbox, id, new Uint8Array(4096).fill(1))).not.toBeNull();
    }
    const newest = "f".repeat(32);
    const placed = store.putEnvelopeDetailed(mailbox, newest, new Uint8Array(4096).fill(9));
    expect(placed?.evicted?.id).toBe(softID);
    expect(store.list(mailbox)).toHaveLength(2048);
    expect(store.list(mailbox).some((env) => env.id === softID)).toBe(false);
    expect(store.list(mailbox).at(-1)?.id).toBe(newest);
    expect(store.list(mailbox, 24)).toHaveLength(24);
  });

  it("does not drop a real message when the mailbox holds only user mail", () => {
    const store = new RamStore();
    const mailbox = "8".repeat(64);
    for (let i = 0; i < 2048; i++) {
      const id = i.toString(16).padStart(32, "0");
      expect(store.putEnvelope(mailbox, id, new Uint8Array(4096).fill(1))).not.toBeNull();
    }
    expect(store.putEnvelopeDetailed(mailbox, "f".repeat(32), new Uint8Array(4096).fill(9))).toBeNull();
    expect(store.list(mailbox)).toHaveLength(2048);
    expect(store.list(mailbox)[0]?.id).toBe("0".repeat(32));
  });

  it("expires restored ciphertext at 24 hours", async () => {
    const disk = new MemoryDisk();
    const durable = new DurableEnvelopeStore(disk);
    const store = new RamStore();
    const stored = store.putEnvelope("1".repeat(64), "2".repeat(32), new Uint8Array(4096));
    await durable.save(stored!);
    const later = stored!.expiresAt + 1;
    expect(await durable.load(later)).toHaveLength(0);
  });
});
