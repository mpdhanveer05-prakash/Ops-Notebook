import { test, expect } from "@playwright/test"

const PAGES = ["/", "/courses/", "/paths/", "/catalog/", "/progress/", "/contact/"]

for (const url of PAGES) {
  test(`Layout screenshot: ${url}`, async ({ page }) => {
    await page.goto(url, { waitUntil: "load" })
    // Allow fonts/images to settle
    await page.waitForTimeout(500)
    await expect(page).toHaveScreenshot({ maxDiffPixelRatio: 0.05, fullPage: true })
  })
}
