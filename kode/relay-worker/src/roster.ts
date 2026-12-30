import { DurableObject } from "cloudflare:workers";
import {
  SFU_SESSION_IDLE_MS,
  SIMULTANEOUS_CAMERAS_MAX,
  VOICE_PARTICIPANTS_MAX,
} from "./constants";
import type { Env } from "./env";

export type TrackKind = "audio" | "video" | "screen";

export interface RosterTrack {
  trackName: string;
  kind: TrackKind;
  mid?: string;
}

export interface RosterParticipant {
  identity: string;
  sessionId: string;
  joinedAt: number;
  lastSeen: number;
  cameraOn: boolean;
  screenShare: boolean;
  tracks: RosterTrack[];
}

export interface RosterSnapshot {
  room: string;
  participants: RosterParticipant[];
  cameras: number;
  epoch: number;
  muted?: string[];
  selfMuted?: string[];
}

export class CallRosterState {
  readonly participants = new Map<string, RosterParticipant>();
  readonly muted = new Set<string>();
  readonly selfMuted = new Set<string>();
  epoch = 1;

  constructor(
    readonly room: string,
    private readonly now: () => number = () => Date.now(),
  ) {}

  sweep(): void {
    const cutoff = this.now() - SFU_SESSION_IDLE_MS;
    let changed = false;
    for (const [identity, participant] of this.participants) {
      if (participant.lastSeen < cutoff) {
        this.participants.delete(identity);
        this.selfMuted.delete(identity);
        changed = true;
      }
    }
    if (changed) this.epoch += 1;
  }

  join(identity: string, sessionId: string): { ok: true; participant: RosterParticipant } | { ok: false; c: string } {
    this.sweep();
    const existing = this.participants.get(identity);
    if (existing) {
      existing.sessionId = sessionId;
      existing.lastSeen = this.now();
      return { ok: true, participant: existing };
    }
    if (this.participants.size >= VOICE_PARTICIPANTS_MAX) {
      return { ok: false, c: "room_full" };
    }
    const participant: RosterParticipant = {
      identity,
      sessionId,
      joinedAt: this.now(),
      lastSeen: this.now(),
      cameraOn: false,
      screenShare: false,
      tracks: [],
    };
    this.participants.set(identity, participant);
    this.epoch += 1;
    return { ok: true, participant };
  }

  leave(identity: string): boolean {
    this.sweep();
    const removed = this.participants.delete(identity);
    this.muted.delete(identity);
    this.selfMuted.delete(identity);
    if (removed) this.epoch += 1;
    return removed;
  }

  touch(identity: string): RosterParticipant | null {
    this.sweep();
    const participant = this.participants.get(identity);
    if (!participant) return null;
    participant.lastSeen = this.now();
    return participant;
  }

  sessionOwner(sessionId: string): RosterParticipant | null {
    this.sweep();
    for (const participant of this.participants.values()) {
      if (participant.sessionId === sessionId) return participant;
    }
    return null;
  }

  setTracks(identity: string, tracks: RosterTrack[]): { ok: true } | { ok: false; c: string } {
    const participant = this.touch(identity);
    if (!participant) return { ok: false, c: "not_in_room" };
    if (this.muted.has(identity) && tracks.some((track) => track.kind === "audio")) {
      return { ok: false, c: "muted" };
    }
    const wantsCamera = tracks.some((track) => track.kind === "video");
    const wantsScreen = tracks.some((track) => track.kind === "screen");
    if (wantsCamera && !participant.cameraOn && this.cameraCount() >= SIMULTANEOUS_CAMERAS_MAX) {
      return { ok: false, c: "camera_limit" };
    }
    if (wantsScreen && !participant.screenShare && this.screenShareCount() >= 1) {
      return { ok: false, c: "screen_limit" };
    }
    participant.tracks = tracks;
    participant.cameraOn = wantsCamera;
    participant.screenShare = wantsScreen;
    return { ok: true };
  }

  setCamera(identity: string, on: boolean, screenShare: boolean): { ok: true } | { ok: false; c: string } {
    const participant = this.touch(identity);
    if (!participant) return { ok: false, c: "not_in_room" };
    if (on && !participant.cameraOn && this.cameraCount() >= SIMULTANEOUS_CAMERAS_MAX) {
      return { ok: false, c: "camera_limit" };
    }
    if (screenShare && !participant.screenShare && this.screenShareCount() >= 1) {
      return { ok: false, c: "screen_limit" };
    }
    participant.cameraOn = on;
    participant.screenShare = screenShare;
    if (!on && !screenShare) {
      participant.tracks = participant.tracks.filter((track) => track.kind === "audio");
    }
    return { ok: true };
  }

  cameraCount(): number {
    let count = 0;
    for (const participant of this.participants.values()) {
      if (participant.cameraOn) count += 1;
    }
    return count;
  }

  screenShareCount(): number {
    let count = 0;
    for (const participant of this.participants.values()) {
      if (participant.screenShare) count += 1;
    }
    return count;
  }

  snapshot(): RosterSnapshot {
    this.sweep();
    return {
      room: this.room,
      participants: [...this.participants.values()].map((participant) => ({
        ...participant,
        tracks: participant.tracks.map((track) => ({ ...track })),
      })),
      cameras: this.cameraCount(),
      epoch: this.epoch,
      muted: [...this.muted],
      selfMuted: [...this.selfMuted],
    };
  }

  restore(snapshot: RosterSnapshot): void {
    this.participants.clear();
    this.muted.clear();
    this.selfMuted.clear();
    for (const identity of snapshot.muted ?? []) this.muted.add(identity);
    for (const identity of snapshot.selfMuted ?? []) this.selfMuted.add(identity);
    this.epoch = snapshot.epoch || 1;
    for (const participant of snapshot.participants ?? []) {
      if (!participant?.identity || !participant.sessionId) continue;
      this.participants.set(participant.identity, {
        ...participant,
        tracks: (participant.tracks ?? []).map((track) => ({ ...track })),
      });
    }
  }
}

export class CallRosterV3 extends DurableObject<Env> {
  private state: CallRosterState | null = null;

  private roster(room: string): CallRosterState {
    if (!this.state || this.state.room !== room) {
      this.state = new CallRosterState(room);
    }
    return this.state;
  }

  private async load(room: string): Promise<CallRosterState> {
    if (this.state?.room === room) return this.state;
    const roster = new CallRosterState(room);
    const saved = await this.ctx.storage.get<RosterSnapshot>("roster");
    if (saved?.room === room) roster.restore(saved);
    this.state = roster;
    return roster;
  }

  private async persist(roster: CallRosterState): Promise<void> {
    await this.ctx.storage.put("roster", roster.snapshot());
  }

  async fetch(request: Request): Promise<Response> {
    const identity = request.headers.get("x-kode-identity") ?? "";
    if (!/^[0-9a-f]{64}$/.test(identity)) {
      return json(401, { ok: false, c: "unsigned" });
    }
    const url = new URL(request.url);
    const body = request.method === "GET" ? {} : await readJson(request);
    const room = typeof body.room === "string" ? body.room : (url.searchParams.get("room") ?? "");
    if (!room) return json(400, { ok: false, c: "bad_room" });
    const roster = await this.load(room);
    const path = url.pathname;

    if (path.endsWith("/join")) {
      const sessionId = typeof body.sessionId === "string" ? body.sessionId : "";
      if (!sessionId) return json(400, { ok: false, c: "bad_session" });
      const joined = roster.join(identity, sessionId);
      if (!joined.ok) return json(409, { ok: false, c: joined.c });
      await this.persist(roster);
      return json(200, { ok: true, roster: roster.snapshot() });
    }
    if (path.endsWith("/leave")) {
      roster.leave(identity);
      await this.persist(roster);
      return json(200, { ok: true, roster: roster.snapshot() });
    }
    if (path.endsWith("/moderate")) {
      const target = typeof body.target === "string" ? body.target.toLowerCase() : "";
      const action = body.action === "mute" || body.action === "kick" ? body.action : "";
      if (!/^[0-9a-f]{64}$/.test(target) || !action || target === identity) {
        return json(400, { ok: false, c: "bad_moderate" });
      }
      const before = roster.participants.get(target);
      const sessionId = before?.sessionId ?? "";
      const tracks = before?.tracks.map((track) => ({ ...track })) ?? [];
      if (action === "kick") roster.leave(target);
      else {
        const participant = roster.touch(target);
        if (participant) {
          roster.muted.add(target);
          participant.tracks = participant.tracks.filter((track) => track.kind !== "audio");
          participant.cameraOn = participant.tracks.some((track) => track.kind === "video");
          roster.epoch += 1;
        }
      }
      await this.persist(roster);
      return json(200, { ok: true, roster: roster.snapshot(), sessionId, tracks });
    }
    if (path.endsWith("/self-mute")) {
      const participant = roster.touch(identity);
      if (!participant) return json(409, { ok: false, c: "not_in_room" });
      if (body.muted === true) roster.selfMuted.add(identity);
      else roster.selfMuted.delete(identity);
      roster.epoch += 1;
      await this.persist(roster);
      return json(200, { ok: true, roster: roster.snapshot() });
    }
    if (path.endsWith("/roster")) {
      roster.touch(identity);
      await this.persist(roster);
      return json(200, { ok: true, roster: roster.snapshot() });
    }
    if (path.endsWith("/summary")) {
      const snap = roster.snapshot();
      await this.persist(roster);
      return json(200, {
        ok: true,
        summary: {
          room: snap.room,
          count: snap.participants.length,
          cameras: snap.cameras,
          identities: snap.participants.map((participant) => participant.identity),
        },
      });
    }
    if (path.endsWith("/tracks")) {
      const tracks = parseTracks(body.tracks);
      if (!tracks) return json(400, { ok: false, c: "bad_tracks" });
      const updated = roster.setTracks(identity, tracks);
      if (!updated.ok) return json(409, { ok: false, c: updated.c });
      await this.persist(roster);
      return json(200, { ok: true, roster: roster.snapshot() });
    }
    if (path.endsWith("/camera")) {
      const on = body.on === true;
      const screenShare = body.screenShare === true;
      const updated = roster.setCamera(identity, on, screenShare);
      if (!updated.ok) return json(409, { ok: false, c: updated.c });
      await this.persist(roster);
      return json(200, { ok: true, roster: roster.snapshot() });
    }
    if (path.endsWith("/owner")) {
      const sessionId = typeof body.sessionId === "string" ? body.sessionId : "";
      const owner = roster.sessionOwner(sessionId);
      if (!owner || owner.identity !== identity) return json(403, { ok: false, c: "session_mismatch" });
      roster.touch(identity);
      await this.persist(roster);
      return json(200, { ok: true });
    }
    return json(404, { ok: false, c: "not_found" });
  }
}

function parseTracks(raw: unknown): RosterTrack[] | null {
  if (!Array.isArray(raw) || raw.length > 4) return null;
  const tracks: RosterTrack[] = [];
  for (const item of raw) {
    if (!item || typeof item !== "object") return null;
    const rec = item as Record<string, unknown>;
    const trackName = typeof rec.trackName === "string" ? rec.trackName : "";
    const kind = rec.kind === "audio" || rec.kind === "video" || rec.kind === "screen" ? rec.kind : null;
    if (!trackName || trackName.length > 64 || !kind) return null;
    const mid = typeof rec.mid === "string" ? rec.mid : undefined;
    tracks.push({ trackName, kind, mid });
  }
  return tracks;
}

async function readJson(request: Request): Promise<Record<string, unknown>> {
  try {
    const value = (await request.json()) as unknown;
    if (value && typeof value === "object" && !Array.isArray(value)) return value as Record<string, unknown>;
  } catch {
    /* ignore */
  }
  return {};
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}
