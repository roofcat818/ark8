/** Curated MSN-inspired encrypted winks. Unknown ids are rejected. */
export const WINK_IDS = ['kiss', 'water_balloon', 'spark'] as const;
export type WinkId = (typeof WINK_IDS)[number];

export const WINK_LABELS: Record<WinkId, string> = {
  kiss: 'Kiss',
  water_balloon: 'Water Balloon',
  spark: 'Ping/Spark',
};

export function isWinkId(value: string | undefined | null): value is WinkId {
  return !!value && (WINK_IDS as readonly string[]).includes(value);
}

export function winkLabel(id: string): string {
  return isWinkId(id) ? WINK_LABELS[id] : 'Wink';
}
