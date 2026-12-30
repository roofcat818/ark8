import { describe, expect, it } from "vitest";
import { CallRosterState } from "../src/roster";

describe("self mute roster", () => {
  it("keeps self mute separate from moderator mute and clears it on leave", () => {
    const roster = new CallRosterState("room");
    expect(roster.join("a".repeat(64), "session-a").ok).toBe(true);
    roster.selfMuted.add("a".repeat(64));
    roster.muted.add("b".repeat(64));
    const snap = roster.snapshot();
    expect(snap.selfMuted).toEqual(["a".repeat(64)]);
    expect(snap.muted).toEqual(["b".repeat(64)]);
    roster.leave("a".repeat(64));
    expect(roster.snapshot().selfMuted).toEqual([]);
    expect(roster.snapshot().muted).toEqual(["b".repeat(64)]);
  });
});
