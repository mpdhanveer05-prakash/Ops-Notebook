const { defineConfig } = require("@playwright/test");

module.exports = defineConfig({
  testDir: ".",
  testMatch: "*.spec.js",
  retries: 0, // no hidden retries: a flaky test must be visible and fixed, not masked
  reporter: [["list"], ["html", { open: "never" }]],
  use: {
    baseURL: process.env.WEB_URL || "http://127.0.0.1:8080",
    headless: true,
    trace: "retain-on-failure",
  },
});
