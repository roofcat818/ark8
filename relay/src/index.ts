import { startRelay } from './server.js';
import { loadConfig } from './config.js';
import { log } from './log.js';

const config = loadConfig();
try {
  await startRelay(config);
} catch {
  log('fatal', { ok: false });
  process.exit(1);
}
