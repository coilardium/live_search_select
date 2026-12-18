// Browser smoke tests for the demo app. Dev-only tooling: never part of the Hex package.
// Run from demo/e2e: `npm install`, `npx playwright install chromium`, `npx playwright test`.
const {defineConfig, devices} = require("@playwright/test")

const PORT = process.env.LSS_E2E_PORT || "4123"

module.exports = defineConfig({
  testDir: "./tests",
  fullyParallel: false,
  workers: 1,
  timeout: 60_000,
  expect: {timeout: 10_000},
  reporter: [["list"]],
  use: {
    baseURL: `http://127.0.0.1:${PORT}`,
    trace: "retain-on-failure",
  },
  projects: [
    {name: "chromium", use: {...devices["Desktop Chrome"]}},
    ...(process.env.LSS_E2E_FIREFOX ? [{name: "firefox", use: {...devices["Desktop Firefox"]}}] : []),
  ],
  webServer: {
    command: "mix phx.server",
    cwd: "..",
    env: {PORT, MIX_ENV: "dev"},
    url: `http://127.0.0.1:${PORT}`,
    reuseExistingServer: false,
    timeout: 180_000,
    stdout: "ignore",
    stderr: "pipe",
  },
})
