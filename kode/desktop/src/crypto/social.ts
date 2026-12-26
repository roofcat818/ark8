import { b64decode, b64encode, readU32be, u32be, concatBytes } from "./bytes.js";

export interface SharedProfile {
  displayName: string;
  bio?: string;
  presence?: string;
  avatarStyle?: string;
  photoJPEG?: Uint8Array;
  avatarHidden: boolean;
  aboutHidden: boolean;
}

export function maskProfile(input: {
  displayName: string;
  bio: string;
  presence: string;
  avatarStyle: string;
  photoJPEG?: Uint8Array;
  shareAvatar: boolean;
  shareAbout: boolean;
}): SharedProfile {
  return {
    displayName: input.displayName,
    bio: input.shareAbout ? input.bio : undefined,
    presence: input.shareAbout ? input.presence : undefined,
    avatarStyle: input.shareAvatar ? input.avatarStyle : undefined,
    photoJPEG: input.shareAvatar ? input.photoJPEG : undefined,
    avatarHidden: !input.shareAvatar,
    aboutHidden: !input.shareAbout,
  };
}

export function encodeProfile(profile: SharedProfile): Uint8Array {
  const json: Record<string, unknown> = {
    displayName: profile.displayName,
    avatarHidden: profile.avatarHidden,
    aboutHidden: profile.aboutHidden,
  };
  if (profile.bio) json.bio = profile.bio;
  if (profile.presence) json.presence = profile.presence;
  if (profile.avatarStyle) json.avatarStyle = profile.avatarStyle;
  if (profile.photoJPEG) json.photoJPEG = b64encode(profile.photoJPEG);
  return new TextEncoder().encode(JSON.stringify(json));
}

export function decodeProfile(data: Uint8Array): SharedProfile {
  const json = JSON.parse(new TextDecoder().decode(data)) as Record<string, unknown>;
  return {
    displayName: String(json.displayName ?? ""),
    bio: typeof json.bio === "string" ? json.bio : undefined,
    presence: typeof json.presence === "string" ? json.presence : undefined,
    avatarStyle: typeof json.avatarStyle === "string" ? json.avatarStyle : undefined,
    photoJPEG: typeof json.photoJPEG === "string" ? b64decode(json.photoJPEG) : undefined,
    avatarHidden: Boolean(json.avatarHidden),
    aboutHidden: Boolean(json.aboutHidden),
  };
}

export function encodeVideoNote(viewOnce: boolean, duration: number, mp4: Uint8Array): Uint8Array {
  return concatBytes(Uint8Array.of(viewOnce ? 1 : 0), u32be(Math.max(0, Math.round(duration * 1000))), mp4);
}

export function decodeVideoNote(data: Uint8Array): { viewOnce: boolean; duration: number; mp4: Uint8Array } | null {
  if (data.length < 6) return null;
  return {
    viewOnce: data[0] === 1,
    duration: readU32be(data, 1) / 1000,
    mp4: data.slice(5),
  };
}

const MSN: Array<[string, string]> = [
  [":'(", "😢"], [":-D", "😃"], [":D", "😃"], [":-)", "🙂"], [":)", "🙂"],
  [":-(", "🙁"], [":(", "🙁"], [":-p", "😛"], [":-P", "😛"], [":p", "😛"], [":P", "😛"],
  [";-)", "😉"], [";)", "😉"], ["<3", "❤️"], ["(L)", "❤️"], ["(K)", "💋"], ["(H)", "😎"],
  ["(Y)", "👍"], ["(N)", "👎"], [":-O", "😮"], [":O", "😮"], [":-@", "😡"], [":@", "😡"],
  ["O:)", "😇"], [":-/", "😕"], [":/", "😕"], ["B)", "😎"], ["B-)", "😎"],
];

export function convertMsn(text: string): string {
  let out = text;
  for (const [shortcut, emoji] of [...MSN].sort((a, b) => b[0].length - a[0].length)) {
    out = out.split(shortcut).join(emoji);
  }
  return out;
}
