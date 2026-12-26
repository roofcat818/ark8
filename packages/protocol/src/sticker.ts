/** Original ARK8 sticker packs. Ids only — artwork is drawn procedurally in the client. */
const LEGACY_STICKER_IDS = [
  'ark',
  'eight',
  'phosphor',
  'pin',
  'wipe',
  'relay',
  'sanctuary',
  'nudge',
] as const;

export const ROBOT_STICKER_CAST = ['kite', 'rook', 'vane', 'hex', 'lumen', 'nyx', 'sol', 'wisp'] as const;
export const ROBOT_STICKER_REACTS = ['lol', 'love', 'shock', 'cool', 'gg', 'sleepy', 'wave', 'fire'] as const;
export const RETRO_STICKER_IDS = [
  'retro_smile',
  'retro_grin',
  'retro_wink',
  'retro_tongue',
  'retro_sad',
  'retro_cry',
  'retro_cool',
  'retro_heart',
  'retro_kiss',
  'retro_angry',
  'retro_sleep',
  'retro_party',
] as const;
export const DAILY_STICKER_IDS = [
  'daily_lol',
  'daily_love',
  'daily_shock',
  'daily_cool',
  'daily_gg',
  'daily_sleepy',
  'daily_wave',
  'daily_fire',
  'daily_ok',
  'daily_no',
  'daily_yes',
  'daily_think',
] as const;

export const ROBOT_STICKER_IDS = ROBOT_STICKER_CAST.flatMap((cast) =>
  ROBOT_STICKER_REACTS.map((react) => `robot_${cast}_${react}`),
);

export const STICKER_IDS = [
  ...LEGACY_STICKER_IDS,
  ...ROBOT_STICKER_IDS,
  ...RETRO_STICKER_IDS,
  ...DAILY_STICKER_IDS,
] as const;
export type StickerId = (typeof STICKER_IDS)[number];

export const STICKER_LABELS: Record<string, string> = {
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
  return STICKER_LABELS[id] ?? (isStickerId(id) ? id : 'Sticker');
}
