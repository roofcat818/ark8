/**
 * Zero-trace logger. Never accepts or prints client IPs, user agents,
 * request headers, mailbox tokens, invite slots, or envelope bytes.
 */
export type LogLevel = "silent" | "error" | "info";

const FORBIDDEN = [
  /\b\d{1,3}(?:\.\d{1,3}){3}\b/,
  /\b(?:[0-9a-f]{0,4}:){2,7}[0-9a-f]{0,4}\b/i,
  /user-agent/i,
  /x-forwarded-for/i,
  /x-real-ip/i,
  /forwarded:/i,
  /remoteAddress/i,
  /remoteFamily/i,
];

export class ZeroLog {
  private readonly lines: string[] = [];
  constructor(
    private readonly level: LogLevel = "info",
    private readonly sink: (line: string) => void = (line) => {
      process.stdout.write(line + "\n");
    },
  ) {}

  info(event: string, counts?: Record<string, number>): void {
    if (this.level === "silent" || this.level === "error") return;
    this.emit("info", event, counts);
  }

  error(event: string, counts?: Record<string, number>): void {
    if (this.level === "silent") return;
    this.emit("error", event, counts);
  }

  snapshot(): string[] {
    return [...this.lines];
  }

  private emit(
    level: string,
    event: string,
    counts?: Record<string, number>,
  ): void {
    const safeEvent = sanitize(event);
    const payload: Record<string, unknown> = {
      t: Date.now(),
      level,
      event: safeEvent,
    };
    if (counts) {
      const safeCounts: Record<string, number> = {};
      for (const [k, v] of Object.entries(counts)) {
        if (typeof v === "number" && Number.isFinite(v)) {
          safeCounts[sanitize(k)] = v;
        }
      }
      payload.n = safeCounts;
    }
    const line = JSON.stringify(payload);
    this.lines.push(line);
    this.sink(line);
  }
}

function sanitize(value: string): string {
  let out = value.slice(0, 80);
  for (const re of FORBIDDEN) {
    out = out.replace(re, "[redacted]");
  }
  return out;
}

export function containsForbiddenTrace(text: string): boolean {
  return FORBIDDEN.some((re) => re.test(text));
}
