/** Eight original ARK8 POV effects. Nudge stays a rate-limited control message. */
export const EFFECT_IDS = [
  'nudge',
  'kiss',
  'water_balloon',
  'hug',
  'knock',
  'high_five',
  'shhh',
  'wink',
] as const;
export type EffectId = (typeof EFFECT_IDS)[number];

export const WINK_IDS = [
  'kiss',
  'water_balloon',
  'hug',
  'knock',
  'high_five',
  'shhh',
  'wink',
] as const;
export type WinkId = (typeof WINK_IDS)[number];

export const WINK_LABELS: Record<WinkId, string> = {
  kiss: 'Kiss',
  water_balloon: 'Water Balloon',
  hug: 'Hug',
  knock: 'Knock',
  high_five: 'High Five',
  shhh: 'Shhh',
  wink: 'Wink',
};

export function isEffectId(value: string | undefined | null): value is EffectId {
  return !!value && (EFFECT_IDS as readonly string[]).includes(value);
}

export function isWinkId(value: string | undefined | null): value is WinkId {
  return !!value && (WINK_IDS as readonly string[]).includes(value);
}

export function winkLabel(id: string): string {
  return isWinkId(id) ? WINK_LABELS[id] : 'Wink';
}
