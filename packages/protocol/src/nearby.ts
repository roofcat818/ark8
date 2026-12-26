import { aeadDecrypt, aeadEncrypt } from './aead.js';
import { bytesToB64, b64ToBytes, fromUtf8, utf8 } from './bytes.js';
import { hkdfSha256 } from './kdf.js';

export type NearbyKind = 'ble' | 'wifi_direct' | 'multipeer' | 'memory';

export interface NearbyPeer {
  id: string;
  pin?: string;
  kind: NearbyKind;
}

export interface NearbyEnvelope {
  v: 1;
  fromPin: string;
  toPin: string;
  blob: string;
}

/**
 * Pluggable nearby transport. Native BLE, Wi-Fi Direct, and
 * MultipeerConnectivity implementations speak this interface.
 */
export interface NearbyTransport {
  readonly kind: NearbyKind;
  start(): Promise<void>;
  stop(): Promise<void>;
  advertise(pin: string): Promise<void>;
  discover(): Promise<NearbyPeer[]>;
  send(peerId: string, frame: Uint8Array): Promise<void>;
  onFrame(handler: (peerId: string, frame: Uint8Array) => void): void;
}

export function nearbyWrapKey(sharedSecret: Uint8Array): Uint8Array {
  return hkdfSha256(sharedSecret, undefined, 'ARK8-Nearby-v1', 32);
}

export function sealNearby(sharedSecret: Uint8Array, envelope: NearbyEnvelope): Uint8Array {
  const key = nearbyWrapKey(sharedSecret);
  return aeadEncrypt(key, utf8(JSON.stringify(envelope)), utf8('ARK8-Nearby-AAD'));
}

export function openNearby(sharedSecret: Uint8Array, frame: Uint8Array): NearbyEnvelope {
  const key = nearbyWrapKey(sharedSecret);
  const pt = aeadDecrypt(key, frame, utf8('ARK8-Nearby-AAD'));
  return JSON.parse(fromUtf8(pt)) as NearbyEnvelope;
}

export class MemoryNearbyHub {
  private peers = new Map<string, MemoryNearbyTransport>();

  attach(pin: string): MemoryNearbyTransport {
    const t = new MemoryNearbyTransport(this, pin);
    this.peers.set(pin, t);
    return t;
  }

  deliver(from: string, to: string, frame: Uint8Array): void {
    const dest = this.peers.get(to);
    if (!dest) throw new Error('nearby peer not found');
    dest.receive(from, frame);
  }

  list(except: string): NearbyPeer[] {
    return [...this.peers.keys()].filter((p) => p !== except).map((id) => ({ id, pin: id, kind: 'memory' as const }));
  }
}

export class MemoryNearbyTransport implements NearbyTransport {
  readonly kind = 'memory' as const;
  private handler: ((peerId: string, frame: Uint8Array) => void) | null = null;
  private advertised = false;

  constructor(
    private readonly hub: MemoryNearbyHub,
    private readonly pin: string,
  ) {}

  async start(): Promise<void> {}
  async stop(): Promise<void> {
    this.advertised = false;
  }
  async advertise(_pin: string): Promise<void> {
    this.advertised = true;
  }
  async discover(): Promise<NearbyPeer[]> {
    return this.hub.list(this.pin);
  }
  async send(peerId: string, frame: Uint8Array): Promise<void> {
    this.hub.deliver(this.pin, peerId, frame);
  }
  onFrame(handler: (peerId: string, frame: Uint8Array) => void): void {
    this.handler = handler;
  }
  receive(peerId: string, frame: Uint8Array): void {
    this.handler?.(peerId, frame);
  }
}

export function encodeNearbyBlob(envelopeJson: string): string {
  return bytesToB64(utf8(envelopeJson));
}

export function decodeNearbyBlob(blob: string): string {
  return fromUtf8(b64ToBytes(blob));
}
