export interface Env {
  RELAY_HUB: DurableObjectNamespace;
  IP_LIMITER?: RateLimit;
  IDENTITY_LIMITER?: RateLimit;
  CALL_LIMITER?: RateLimit;
  TURN_LIMITER?: RateLimit;
  TURN_KEY_ID?: string;
  TURN_KEY_API_TOKEN?: string;
  KODE_PUBLIC_BASE?: string;
  ALLOW_DEBUG_STATS?: string;
  TEST_NO_KEEPALIVE?: string;
}

export interface RateLimit {
  limit(options: { key: string }): Promise<{ success: boolean }>;
}
