import { createHmac, createHash } from 'node:crypto';

export function turnCredentials(secret: string, pin: string, ttlSec: number, now = Date.now()): {
  username: string;
  credential: string;
  ttl: number;
} {
  const expiry = Math.floor(now / 1000) + ttlSec;
  const subject = createHash('sha256').update(`ARK8-TURN-v1|${pin}`).digest('hex').slice(0, 16);
  const username = `${expiry}:${subject}`;
  const credential = createHmac('sha1', secret).update(username).digest('base64');
  return { username, credential, ttl: ttlSec };
}
