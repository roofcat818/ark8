const ALLOWED_EVENTS = new Set(['listen', 'fatal']);

/** Zero-log policy: only non-identifying lifecycle events. Never IPs, PINs, paths, or sizes. */
export function log(event: string, fields: Record<string, string | number | boolean> = {}): void {
  if (!ALLOWED_EVENTS.has(event)) return;
  const safe: Record<string, string | number | boolean> = { event, t: Date.now() };
  for (const [k, v] of Object.entries(fields)) {
    if (/ip|addr|remote|xff|forwarded|pin|path|size|bytes|from|to|peer/i.test(k)) continue;
    if (typeof v === 'string' && /[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}/i.test(v)) continue;
    safe[k] = v;
  }
  process.stdout.write(`${JSON.stringify(safe)}\n`);
}
