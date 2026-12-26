import { RelayServer } from "./server.js";
import { ZeroLog } from "./log.js";

const port = Number(process.env.PORT ?? process.env.KODE_RELAY_PORT ?? "8080");
const host = process.env.KODE_RELAY_HOST ?? "0.0.0.0";
const log = new ZeroLog(process.env.KODE_RELAY_LOG === "silent" ? "silent" : "info");

const server = new RelayServer({ host, port, log });

server.listen().catch(() => {
  log.error("listen_failed");
  process.exit(1);
});

function shutdown(): void {
  server.close().finally(() => process.exit(0));
}

process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);
