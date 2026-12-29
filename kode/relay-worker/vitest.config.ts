import { cloudflareTest } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.jsonc" },
      miniflare: {
        bindings: {
          ALLOW_DEBUG_STATS: "1",
          TEST_NO_KEEPALIVE: "1",
          GIF_PROXY_SECRET: "gif-test-secret",
          ALLOWED_COUNTRIES: "TR",
        },
      },
    }),
  ],
  test: {
    fileParallelism: false,
  },
});
