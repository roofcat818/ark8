import { createHmac } from 'node:crypto';

export function turnCredentials(secret: string, pin: string, ttlSec: number, now = Date.now()): {
  username: string;
  credential: string;
  ttl: number;
} {
  const expiry = Math.floor(now / 1000) + ttlSec;
  const username = `${expiry}:${pin}`;
  const credential = createHmac('sha1', secret).update(username).digest('base64');
  return { username, credential, ttl: ttlSec };
}
