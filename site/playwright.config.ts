import { defineConfig, devices } from "@playwright/test"

export default defineConfig({
  testDir: "./tests",
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: 4,
  timeout: 60000,
  reporter: [["html", { outputFolder: "playwright-report" }], ["list"]],
  use: {
    baseURL: "http://localhost:3000",
    trace: "on-first-retry",
  },
  projects: [
    // iPhone SE (small phone)
    {
      name: "iPhone SE",
      use: { ...devices["iPhone SE"] },
    },
    // iPhone 14
    {
      name: "iPhone 14",
      use: { ...devices["iPhone 14"] },
    },
    // iPhone 15 Pro Max
    {
      name: "iPhone 15 Pro Max",
      use: { ...devices["iPhone 15 Pro Max"] },
    },
    // iPad Mini 6
    {
      name: "iPad Mini 6",
      use: { ...devices["iPad Mini"] },
    },
    // iPad Pro 12.9
    {
      name: "iPad Pro 12.9",
      use: { ...devices["iPad Pro 11"] },
    },
    // Samsung Galaxy S24 (Chromium)
    {
      name: "Samsung Galaxy S24",
      use: {
        browserName: "chromium",
        viewport: { width: 360, height: 780 },
        deviceScaleFactor: 3,
        isMobile: true,
        hasTouch: true,
        userAgent:
          "Mozilla/5.0 (Linux; Android 14; SM-S928B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.6099.230 Mobile Safari/537.36",
      },
    },
    // Pixel 8 (Chromium)
    {
      name: "Pixel 8",
      use: { ...devices["Pixel 7"] },
    },
    // Galaxy S21 (Chromium)
    {
      name: "Galaxy S21",
      use: {
        browserName: "chromium",
        viewport: { width: 360, height: 800 },
        deviceScaleFactor: 3,
        isMobile: true,
        hasTouch: true,
        userAgent:
          "Mozilla/5.0 (Linux; Android 11; SM-G991B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.6099.230 Mobile Safari/537.36",
      },
    },
    // Galaxy Z Fold 5 (Chromium, inner screen)
    {
      name: "Galaxy Z Fold 5",
      use: {
        browserName: "chromium",
        viewport: { width: 904, height: 1176 },
        deviceScaleFactor: 2.625,
        isMobile: true,
        hasTouch: true,
        userAgent:
          "Mozilla/5.0 (Linux; Android 13; SM-F946B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.6099.230 Mobile Safari/537.36",
      },
    },
    // Surface Duo (Chromium)
    {
      name: "Surface Duo",
      use: { ...devices["Surface Duo"] },
    },
    // Pixel 7 (Firefox)
    {
      name: "Pixel 7 Firefox",
      use: {
        browserName: "firefox",
        viewport: { width: 412, height: 915 },
        deviceScaleFactor: 2.625,
        isMobile: true,
        hasTouch: true,
        userAgent:
          "Mozilla/5.0 (Android 13; Mobile; rv:109.0) Gecko/117.0 Firefox/117.0",
      },
    },
  ],
  webServer: {
    command: "npm run dev",
    url: "http://localhost:3000",
    reuseExistingServer: true,
    timeout: 120 * 1000,
  },
})
