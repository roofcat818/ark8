import { startRelay } from './server.js';
import { loadConfig } from './config.js';

const config = loadConfig();
await startRelay(config);
