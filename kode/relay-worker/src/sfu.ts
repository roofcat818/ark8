import { SFU_API_BASE } from "./constants";
import type { Env } from "./env";

export interface SfuCredentials {
  appId: string;
  token: string;
}

export function sfuCredentials(env: Env): SfuCredentials | null {
  const appId = env.SFU_APP_ID?.trim() ?? "";
  const token = env.SFU_APP_TOKEN?.trim() ?? "";
  if (!appId || !token) return null;
  return { appId, token };
}

export function sfuConfigured(env: Env): boolean {
  return sfuCredentials(env) !== null;
}

export async function sfuRequest(
  env: Env,
  method: string,
  path: string,
  body: unknown,
  fetchImpl: typeof fetch = fetch,
): Promise<{ status: number; json: Record<string, unknown> }> {
  const creds = sfuCredentials(env);
  if (!creds) {
    return { status: 503, json: { ok: false, c: "sfu_unavailable" } };
  }
  const url = `${SFU_API_BASE}/apps/${encodeURIComponent(creds.appId)}${path}`;
  const headers: Record<string, string> = {
    Authorization: `Bearer ${creds.token}`,
  };
  const init: RequestInit = { method, headers };
  if (body !== undefined && method !== "GET" && method !== "HEAD") {
    headers["Content-Type"] = "application/json";
    init.body = JSON.stringify(body);
  }
  try {
    const response = await fetchImpl(url, init);
    const text = await response.text();
    let json: Record<string, unknown> = {};
    if (text) {
      try {
        json = JSON.parse(text) as Record<string, unknown>;
      } catch {
        json = { errorDescription: "sfu_bad_json" };
      }
    }
    return { status: response.status, json };
  } catch {
    return { status: 502, json: { ok: false, c: "sfu_upstream" } };
  }
}

export function sfuPublicError(status: number, json: Record<string, unknown>): { status: number; body: Record<string, unknown> } {
  if (status === 503 && json.c === "sfu_unavailable") {
    return { status: 503, body: { ok: false, c: "sfu_unavailable" } };
  }
  if (status >= 200 && status < 300) {
    return { status: 200, body: { ok: true, ...json } };
  }
  return {
    status: status >= 400 && status < 600 ? status : 502,
    body: {
      ok: false,
      c: "sfu_error",
      errorCode: json.errorCode ?? json.c ?? "sfu_error",
    },
  };
}
