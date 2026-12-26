/** Original ARK8 sticker pack. Ids only — artwork is drawn procedurally in the client. */
export const STICKER_IDS = [
  'ark',
  'eight',
  'phosphor',
  'pin',
  'wipe',
  'relay',
  'sanctuary',
  'nudge',
] as const;
export type StickerId = (typeof STICKER_IDS)[number];

export const STICKER_LABELS: Record<StickerId, string> = {
  ark: 'Ark',
  eight: 'Eight',
  phosphor: 'Phosphor',
  pin: 'PIN',
  wipe: 'Wipe',
  relay: 'Relay',
  sanctuary: 'Sanctuary',
  nudge: 'Nudge',
};

export function isStickerId(value: string | undefined | null): value is StickerId {
  return !!value && (STICKER_IDS as readonly string[]).includes(value);
}

export function stickerLabel(id: string): string {
  return isStickerId(id) ? STICKER_LABELS[id] : 'Sticker';
}
