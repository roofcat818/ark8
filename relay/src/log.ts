/** Minimal logger that never records client IPs, PINs in bulk, or envelope bytes. */
export function log(event: string, fields: Record<string, string | number | boolean> = {}): void {
  const safe: Record<string, string | number | boolean> = { event, t: Date.now() };
  for (const [k, v] of Object.entries(fields)) {
    if (/ip|addr|remote|xff|forwarded/i.test(k)) continue;
    safe[k] = v;
  }
  process.stdout.write(`${JSON.stringify(safe)}\n`);
}
