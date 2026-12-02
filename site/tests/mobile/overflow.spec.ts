import { test, expect } from "@playwright/test"
import { checkNoHorizontalOverflow } from "./helpers"

const PAGES = ["/", "/courses/", "/courses/01-it-fundamentals/l01/", "/paths/", "/catalog/", "/progress/", "/contact/"]

/** Navigate and wait for layout to fully settle.
 *  Uses networkidle with a 15s fallback — avoids HMR WebSocket keeping networkidle open
 *  indefinitely on the lesson URL in dev, while still letting JavaScript initialize layout. */
async function gotoAndSettle(page: Parameters<typeof checkNoHorizontalOverflow>[0], url: string) {
  await page.goto(url, { waitUntil: "load" })
  try {
    // Allow up to 15s for networkidle so JavaScript can finish initializing layout.
    // The lesson URL never reaches networkidle in dev (HMR WebSocket), so we catch and fallback.
    await page.waitForLoadState("networkidle", { timeout: 15000 })
  } catch {
    // HMR kept the connection open; wait a bit more for hydration to settle.
    await page.waitForTimeout(2000)
  }
}

for (const url of PAGES) {
  test.describe(`Overflow: ${url}`, () => {
    test("portrait — no horizontal overflow", async ({ page }) => {
      await gotoAndSettle(page, url)
      const violations = await checkNoHorizontalOverflow(page)
      expect(violations, `Overflow on ${url} (portrait): ${JSON.stringify(violations.slice(0, 3))}`).toHaveLength(0)
    })

    test("landscape — no horizontal overflow", async ({ page, viewport, browserName }) => {
      // setViewportSize hangs on Windows geckodriver — known Playwright/Firefox bug
      test.skip(browserName === "firefox", "setViewportSize hangs on Windows geckodriver")
      if (!viewport) return
      await page.setViewportSize({ width: viewport.height, height: viewport.width })
      await gotoAndSettle(page, url)
      const violations = await checkNoHorizontalOverflow(page)
      expect(violations, `Overflow on ${url} (landscape): ${JSON.stringify(violations.slice(0, 3))}`).toHaveLength(0)
    })
  })
}
