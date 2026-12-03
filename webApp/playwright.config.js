import { defineConfig } from '@playwright/test';
export default defineConfig({
  testDir: './tests/browser',
  use: { baseURL: 'http://127.0.0.1:5173', headless: true, channel: process.env.PLAYWRIGHT_CHANNEL || 'chromium' },
  webServer: { command: process.env.WEBAPP_TEST_PREVIEW ? 'npm run preview -- --port 5173' : 'npm run dev', url: 'http://127.0.0.1:5173', reuseExistingServer: !process.env.CI },
  projects: [{ name: 'desktop', use: { viewport: {width: 1280, height: 900} } }, { name: 'mobile', use: {viewport: {width: 390, height: 844} } }]
});
