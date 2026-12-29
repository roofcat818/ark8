export interface Env {
  RELAY_HUB: DurableObjectNamespace;
  CALL_ROSTER: DurableObjectNamespace;
  ACCOUNTS: DurableObjectNamespace;
  FEED_BUCKET?: R2Bucket;
  ALLOWED_COUNTRIES?: string;
  IP_LIMITER?: RateLimit;
  IDENTITY_LIMITER?: RateLimit;
  CALL_LIMITER?: RateLimit;
  TURN_LIMITER?: RateLimit;
  SFU_LIMITER?: RateLimit;
  TURN_KEY_ID?: string;
  TURN_KEY_API_TOKEN?: string;
  SFU_APP_ID?: string;
  SFU_APP_TOKEN?: string;
  GIF_PROXY_SECRET?: string;
  GIF_PROVIDER?: string;
  GIPHY_API_KEY?: string;
  KLIPY_API_KEY?: string;
  KODE_PUBLIC_BASE?: string;
  ALLOW_DEBUG_STATS?: string;
  TEST_NO_KEEPALIVE?: string;
  APNS_KEY_ID?: string;
  APNS_TEAM_ID?: string;
  APNS_P8?: string;
  APNS_HOST?: string;
}

export interface RateLimit {
  limit(options: { key: string }): Promise<{ success: boolean }>;
}
