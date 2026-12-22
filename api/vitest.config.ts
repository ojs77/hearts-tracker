import { fileURLToPath } from 'node:url';
import { cloudflareTest, readD1Migrations } from '@cloudflare/vitest-plugin';
import { defineConfig } from 'vitest/config';

export default defineConfig(async () => {
  const migrations = await readD1Migrations(fileURLToPath(new URL('./migrations', import.meta.url)));
  return {
    // The request limit test sends more than 600 requests.
    test: { testTimeout: 30_000 },
    plugins: [
      cloudflareTest({
        wrangler: { configPath: './wrangler.jsonc' },
        miniflare: {
          bindings: {
            GOOGLE_CLIENT_ID: 'test-client.invalid',
            TEST_MIGRATIONS: migrations,
            // Small daily limits, so that a test can reach them.
            WRITE_LIMIT_ACCOUNT: '10',
            WRITE_LIMIT_TOTAL: '15',
          },
        },
      }),
    ],
  };
});
