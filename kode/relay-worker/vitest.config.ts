import { defineWorkersConfig } from "@cloudflare/vitest-pool-workers/config";

export default defineWorkersConfig({
  test: {
    fileParallelism: false,
    poolOptions: {
      workers: {
        isolatedStorage: false,
        singleWorker: true,
        wrangler: { configPath: "./wrangler.jsonc" },
        miniflare: {
          bindings: {
            ALLOW_DEBUG_STATS: "1",
            TEST_NO_KEEPALIVE: "1",
            GIF_PROXY_SECRET: "gif-test-secret",
            ALLOWED_COUNTRIES: "TR",
          },
        },
      },
    },
  },
});
