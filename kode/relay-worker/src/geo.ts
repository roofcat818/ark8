import type { Env } from "./env";

export function allowedCountries(env: Env): string[] | null {
  const raw = env.ALLOWED_COUNTRIES;
  if (raw === undefined || raw === null) return ["TR"];
  const trimmed = raw.trim();
  if (!trimmed) return null;
  return trimmed
    .split(",")
    .map((part) => part.trim().toUpperCase())
    .filter(Boolean);
}

export function requestCountry(request: Request): string {
  const cf = (request as Request & { cf?: { country?: string } }).cf;
  const fromCf = (cf?.country ?? "").trim().toUpperCase();
  if (fromCf) return fromCf;
  return (request.headers.get("cf-ipcountry") ?? "").trim().toUpperCase();
}

export function regionAllowed(request: Request, env: Env): boolean {
  const allowed = allowedCountries(env);
  if (allowed === null) return true;
  const host = new URL(request.url).hostname;
  if (host === "127.0.0.1" || host === "localhost") return true;
  const country = requestCountry(request);
  return allowed.includes(country);
}
