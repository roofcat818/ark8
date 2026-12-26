/** Eight original ARK8 characters. Only the compact id travels in E2EE payloads. */
export const CHARACTER_IDS = [
  'ark8_char_1',
  'ark8_char_2',
  'ark8_char_3',
  'ark8_char_4',
  'ark8_char_5',
  'ark8_char_6',
  'ark8_char_7',
  'ark8_char_8',
] as const;

export type CharacterId = (typeof CHARACTER_IDS)[number];
export type CharacterPresentation = 'male' | 'female';

export interface Ark8Character {
  id: CharacterId;
  codename: string;
  presentation: CharacterPresentation;
}

export const ARK8_CHARACTERS: readonly Ark8Character[] = [
  { id: 'ark8_char_1', codename: 'KITE', presentation: 'male' },
  { id: 'ark8_char_2', codename: 'ROOK', presentation: 'male' },
  { id: 'ark8_char_3', codename: 'VANE', presentation: 'male' },
  { id: 'ark8_char_4', codename: 'HEX', presentation: 'male' },
  { id: 'ark8_char_5', codename: 'LUMEN', presentation: 'female' },
  { id: 'ark8_char_6', codename: 'NYX', presentation: 'female' },
  { id: 'ark8_char_7', codename: 'SOL', presentation: 'female' },
  { id: 'ark8_char_8', codename: 'WISP', presentation: 'female' },
];

export function isCharacterId(value: string | undefined | null): value is CharacterId {
  return !!value && (CHARACTER_IDS as readonly string[]).includes(value);
}

export function characterById(id: string): Ark8Character | undefined {
  return ARK8_CHARACTERS.find((c) => c.id === id);
}

export function defaultCharacterId(pin: string): CharacterId {
  let n = 0;
  for (let i = 0; i < pin.length; i++) n = (n + pin.charCodeAt(i) * (i + 1)) % CHARACTER_IDS.length;
  return CHARACTER_IDS[n]!;
}

export function resolveCharacterId(value: string | undefined | null, fallbackPin: string): CharacterId {
  return isCharacterId(value) ? value : defaultCharacterId(fallbackPin);
}

export function assertCharacterId(value: string | undefined | null): asserts value is CharacterId {
  if (!isCharacterId(value)) throw new Error('unknown ARK8 character');
}
